-- MR-04 historical compatibility successor for isolated QA only.
-- The selected package's initial migration must already be recorded by Supabase.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
DO $pre$
DECLARE
 v_history text[];
 v_sigs text[]:=ARRAY['public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid)','public.dispatch_interbranch_stock(uuid,uuid)','public.receive_interbranch_stock(uuid,uuid)','public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)'];
 v_oldhash text[]:=ARRAY['48094bef23d54568893426a9c2e8ccb5','5f8bb4a6676f1750dba1adfb6fe5fdc8','53ef1be0ed55dce5a4f1b6c31346dbfe','c0792624261e1e2c5ca5b4afe99df8eb'];
 v_newbody text[]:=ARRAY['4a1cdfe260f8bb291387031f54974d3e','279fa0d220753caafae2d9d2585927ef','83a6984585260179f1cd1178967c3c36','1105c433e28761279abaa132695e992f'];
 v_definition text;
 v_old text;
 i integer;
BEGIN
 SELECT array_agg(version ORDER BY version) INTO v_history
 FROM supabase_migrations.schema_migrations
 WHERE version IN ('20261011120000','20261011121000','20261011121001','20261011121002');
 IF v_history NOT IN (ARRAY['20261011120000','20261011121000']::text[],
                      ARRAY['20261011120000','20261011121002']::text[])
 THEN RAISE EXCEPTION 'MR-04 migration lineage mismatch'; END IF;
 IF EXISTS (SELECT 1 FROM supabase_migrations.schema_migrations
            WHERE version='20261011121000' AND name ~* '^QA_COMPAT_ONLY')
 THEN RAISE EXCEPTION 'Diagnostic QA history is not clean provenance'; END IF;
 IF to_regclass('public.interbranch_stock_requests') IS NULL
    OR to_regclass('public.interbranch_stock_events') IS NULL
 THEN RAISE EXCEPTION 'MR-04 schema missing'; END IF;
 IF (SELECT relrowsecurity IS NOT FALSE OR relforcerowsecurity IS NOT FALSE
     FROM pg_catalog.pg_class WHERE oid='public.inventory_items'::regclass)
 THEN RAISE EXCEPTION 'Inventory RLS baseline mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_attribute
   WHERE attrelid='public.inventory_items'::regclass AND attnum>0 AND NOT attisdropped
   AND has_column_privilege('swiftpress_transfer_owner','public.inventory_items',attname,'UPDATE'))
 THEN RAISE EXCEPTION 'Direct transfer-owner inventory UPDATE found'; END IF;
 IF to_regrole('swiftpress_transfer_item_lock_owner') IS NOT NULL
 THEN RAISE EXCEPTION 'Obsolete helper owner role exists'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_mr03_item_lock_owner')
 THEN RAISE EXCEPTION 'MR-03 helper owner missing'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members
   WHERE roleid='swiftpress_mr03_item_lock_owner'::regrole AND (inherit_option OR set_option))
 THEN RAISE EXCEPTION 'MR-03 helper owner has effective inherited or SET membership'; END IF;
 FOR i IN 1..4 LOOP
  SELECT pg_catalog.pg_get_functiondef(p.oid) INTO v_definition
  FROM pg_catalog.pg_proc p WHERE p.oid=v_sigs[i]::regprocedure
   AND pg_catalog.pg_get_userbyid(p.proowner)='swiftpress_transfer_owner'
   AND p.prosecdef AND p.provolatile='v'
   AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
   AND p.proacl=ARRAY['swiftpress_transfer_owner=X/swiftpress_transfer_owner',
                      'authenticated=X/swiftpress_transfer_owner']::aclitem[];
  IF v_definition IS NULL THEN RAISE EXCEPTION 'MR-04 RPC metadata changed: %',v_sigs[i]; END IF;
  IF to_regprocedure('public.swiftpress_transfer_lock_item(uuid)') IS NULL THEN
   IF md5(v_definition)<>v_oldhash[i]
   THEN RAISE EXCEPTION 'MR-04 RPC source changed: %',v_sigs[i]; END IF;
   v_old:=CASE WHEN i=1 THEN 'FROM public.inventory_items WHERE id=p_item_id FOR SHARE;'
     ELSE 'EXISTS(SELECT 1 FROM public.inventory_items WHERE id=r.inventory_item_id AND is_active FOR SHARE)' END;
   IF (length(v_definition)-length(replace(v_definition,v_old,'')))/length(v_old)<>1
   THEN RAISE EXCEPTION 'MR-04 lock fragment mismatch: %',v_sigs[i]; END IF;
  ELSE
   IF (SELECT md5(p.prosrc) FROM pg_catalog.pg_proc p WHERE p.oid=v_sigs[i]::regprocedure)<>v_newbody[i]
   THEN RAISE EXCEPTION 'MR-04 corrected RPC body changed: %',v_sigs[i]; END IF;
  END IF;
 END LOOP;
 IF to_regprocedure('public.swiftpress_transfer_lock_item(uuid)') IS NULL THEN
  PERFORM pg_catalog.set_config('mr04.apply_item_lock','true',true);
 ELSE
  IF (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
      WHERE oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure)<>'swiftpress_mr03_item_lock_owner'
  THEN RAISE EXCEPTION 'Helper owner mismatch'; END IF;
  IF (SELECT md5(p.prosrc) FROM pg_catalog.pg_proc p
      WHERE p.oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure)<>
      '91b4fa1355d33a3ee536f4c1cdd20403'
  THEN RAISE EXCEPTION 'Helper source mismatch'; END IF;
  PERFORM pg_catalog.set_config('mr04.apply_item_lock','false',true);
 END IF;
 IF pg_catalog.current_setting('mr04.apply_item_lock')='true'
    AND NOT (SELECT rolsuper FROM pg_catalog.pg_roles WHERE rolname=current_user)
    AND NOT EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members
      WHERE roleid='swiftpress_mr03_item_lock_owner'::regrole
        AND member=current_user::regrole AND admin_option)
 THEN RAISE EXCEPTION 'MR-04 item-lock repair requires helper-owner administration'; END IF;
 IF NOT has_function_privilege('swiftpress_transfer_owner','public.current_user_role()','EXECUTE')
    AND current_user<>'swiftpress_function_owner'
    AND NOT (SELECT rolsuper FROM pg_catalog.pg_roles WHERE rolname=current_user)
 THEN RAISE EXCEPTION 'MR-04 authorization grant requires function-owner authority'; END IF;
END $pre$;
CREATE TEMP TABLE mr04_memberships_before ON COMMIT DROP AS SELECT * FROM pg_catalog.pg_auth_members;
CREATE TEMP TABLE mr04_inventory_before ON COMMIT DROP AS
 SELECT relacl,relrowsecurity,relforcerowsecurity FROM pg_catalog.pg_class
 WHERE oid='public.inventory_items'::regclass;
DO $apply$
BEGIN
 IF NOT has_function_privilege('swiftpress_transfer_owner','public.current_user_role()','EXECUTE') THEN
  EXECUTE 'GRANT EXECUTE ON FUNCTION public.current_user_role() TO swiftpress_transfer_owner';
 END IF;
 IF pg_catalog.current_setting('mr04.apply_item_lock')='true' THEN
   EXECUTE $definition$GRANT SELECT(base_unit,units_per_reporting_unit) ON public.inventory_items TO swiftpress_mr03_item_lock_owner$definition$;
   EXECUTE $definition$GRANT swiftpress_mr03_item_lock_owner TO postgres WITH INHERIT FALSE, SET TRUE$definition$;
   EXECUTE $definition$GRANT CREATE ON SCHEMA public TO swiftpress_mr03_item_lock_owner$definition$;
   EXECUTE $definition$SET ROLE swiftpress_mr03_item_lock_owner$definition$;
  EXECUTE $definition$CREATE FUNCTION public.swiftpress_transfer_lock_item(p_item_id uuid)
RETURNS TABLE(base_unit public.inventory_unit,reporting_unit public.inventory_unit,units_per_reporting_unit numeric,is_active boolean)
LANGUAGE sql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $helper$
 SELECT i.base_unit,i.reporting_unit,i.units_per_reporting_unit,i.is_active
 FROM public.inventory_items AS i WHERE i.id=p_item_id FOR SHARE;
$helper$$definition$;
  EXECUTE $definition$REVOKE ALL ON FUNCTION public.swiftpress_transfer_lock_item(uuid) FROM PUBLIC,postgres,anon,authenticated,service_role,supabase_admin$definition$;
  EXECUTE $definition$GRANT EXECUTE ON FUNCTION public.swiftpress_transfer_lock_item(uuid) TO swiftpress_transfer_owner$definition$;
   EXECUTE $definition$RESET ROLE$definition$;
   EXECUTE $definition$REVOKE CREATE ON SCHEMA public FROM swiftpress_mr03_item_lock_owner$definition$;
   EXECUTE $definition$REVOKE swiftpress_mr03_item_lock_owner FROM postgres GRANTED BY postgres$definition$;
   EXECUTE $definition$GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner$definition$;
   EXECUTE $definition$GRANT swiftpress_transfer_owner TO postgres WITH INHERIT FALSE, SET TRUE$definition$;
   EXECUTE $definition$SET ROLE swiftpress_transfer_owner$definition$;
  EXECUTE $definition$CREATE OR REPLACE FUNCTION public.request_interbranch_stock(p_source_branch_id uuid,p_item_id uuid,
  p_unit public.inventory_unit,p_quantity numeric,p_request_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_destination uuid; v_item record; v_base numeric; v_existing public.interbranch_stock_requests%ROWTYPE; v_result jsonb;
BEGIN
 v_destination:=public.current_branch_id();
 IF p_request_id IS NULL OR p_item_id IS NULL OR p_source_branch_id IS NULL OR
    NOT public.is_branch_admin_for(v_destination) THEN RAISE EXCEPTION 'Receiving Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO v_existing FROM public.interbranch_stock_requests WHERE id=p_request_id FOR UPDATE;
 IF FOUND THEN
   IF v_existing.requested_by IS DISTINCT FROM public.current_profile_id()
     OR v_existing.source_branch_id IS DISTINCT FROM p_source_branch_id
     OR v_existing.destination_branch_id IS DISTINCT FROM v_destination
     OR v_existing.inventory_item_id IS DISTINCT FROM p_item_id
     OR v_existing.selected_unit IS DISTINCT FROM p_unit
     OR v_existing.selected_quantity IS DISTINCT FROM p_quantity THEN
       RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
   SELECT result INTO v_result FROM public.interbranch_stock_events WHERE operation_id=p_request_id;
   RETURN v_result;
 END IF;
 IF p_source_branch_id=v_destination OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=p_source_branch_id AND is_active)
    OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_destination AND is_active) THEN
   RAISE EXCEPTION 'Eligible distinct branches required' USING ERRCODE='22023'; END IF;
 IF p_quantity IS NULL OR p_quantity::text IN ('NaN','Infinity','-Infinity') OR p_quantity<=0
    OR p_quantity<>trunc(p_quantity) OR p_quantity>9999999999 THEN
   RAISE EXCEPTION 'Positive whole selected-unit quantity required' USING ERRCODE='22023'; END IF;
 SELECT base_unit,reporting_unit,units_per_reporting_unit,is_active INTO v_item
   FROM public.swiftpress_transfer_lock_item(p_item_id);
 IF NOT FOUND OR NOT v_item.is_active THEN RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
 IF p_unit IS DISTINCT FROM COALESCE(v_item.reporting_unit,v_item.base_unit) THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh and retry' USING ERRCODE='PT409'; END IF;
 v_base:=p_quantity*CASE WHEN p_unit=v_item.base_unit THEN 1 ELSE v_item.units_per_reporting_unit END;
 IF v_base<>round(v_base,4) OR v_base>9999999999.9999 OR
   (v_item.base_unit NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Exact base-unit conversion required' USING ERRCODE='22023'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branch_inventory WHERE branch_id=v_destination AND inventory_item_id=p_item_id) THEN
   RAISE EXCEPTION 'Receiving branch balance required' USING ERRCODE='P0002'; END IF;
 INSERT INTO public.interbranch_stock_requests(id,source_branch_id,destination_branch_id,inventory_item_id,
   requested_by,selected_unit,selected_quantity,base_unit_snapshot,reporting_unit_snapshot,
   conversion_snapshot,requested_base)
 VALUES(p_request_id,p_source_branch_id,v_destination,p_item_id,public.current_profile_id(),
   p_unit,p_quantity,v_item.base_unit,v_item.reporting_unit,v_item.units_per_reporting_unit,v_base)
 ON CONFLICT(id) DO NOTHING;
 SELECT * INTO v_existing FROM public.interbranch_stock_requests WHERE id=p_request_id FOR UPDATE;
 IF v_existing.requested_by IS DISTINCT FROM public.current_profile_id()
   OR v_existing.source_branch_id IS DISTINCT FROM p_source_branch_id
   OR v_existing.destination_branch_id IS DISTINCT FROM v_destination
   OR v_existing.inventory_item_id IS DISTINCT FROM p_item_id
   OR v_existing.selected_unit IS DISTINCT FROM p_unit OR v_existing.selected_quantity IS DISTINCT FROM p_quantity
   OR v_existing.base_unit_snapshot IS DISTINCT FROM v_item.base_unit
   OR v_existing.reporting_unit_snapshot IS DISTINCT FROM v_item.reporting_unit
   OR v_existing.conversion_snapshot IS DISTINCT FROM v_item.units_per_reporting_unit THEN
   RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
 SELECT result INTO v_result FROM public.interbranch_stock_events WHERE operation_id=p_request_id;
 IF FOUND THEN RETURN v_result; END IF;
 v_result:=jsonb_build_object('id',p_request_id,'status','requested','requested_base',v_base);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,result)
 VALUES(p_request_id,p_request_id,'requested',public.current_profile_id(),v_base,v_result);
 RETURN v_result;
END $f$$definition$;
  EXECUTE $definition$CREATE OR REPLACE FUNCTION public.dispatch_interbranch_stock(p_transfer_id uuid,p_operation_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_before numeric; v_result jsonb;
BEGIN
 IF p_operation_id IS NULL THEN RAISE EXCEPTION 'Operation identifier required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN RAISE EXCEPTION 'Source Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>r.id OR e.event_type<>'dispatched' OR e.actor_id<>public.current_profile_id()
     THEN RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result; END IF;
 IF r.status<>'approved' THEN RAISE EXCEPTION 'Approved request required' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
   OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
   OR NOT EXISTS(SELECT 1 FROM public.swiftpress_transfer_lock_item(r.inventory_item_id) WHERE is_active)
   THEN RAISE EXCEPTION 'Active branches and item required' USING ERRCODE='P0002'; END IF;
 SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
   WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id FOR UPDATE;
 IF NOT FOUND OR v_before<r.approved_base THEN RAISE EXCEPTION 'Insufficient source stock' USING ERRCODE='22003'; END IF;
 UPDATE public.branch_inventory SET quantity_on_hand=v_before-r.approved_base
   WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
 INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
   quantity_after,performed_by,idempotency_key,reason,metadata)
 VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-r.approved_base,v_before,v_before-r.approved_base,
   public.current_profile_id(),p_operation_id::text,'Interbranch dispatch',
   jsonb_build_object('transfer_id',r.id,'operation','dispatch','destination_branch_id',r.destination_branch_id));
 UPDATE public.interbranch_stock_requests SET dispatched_base=r.approved_base,status='dispatched' WHERE id=r.id;
 v_result:=jsonb_build_object('id',r.id,'status','dispatched','dispatched_base',r.approved_base);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,result)
 VALUES(p_operation_id,r.id,'dispatched',public.current_profile_id(),r.approved_base,v_result);
 RETURN v_result;
END $f$$definition$;
  EXECUTE $definition$CREATE OR REPLACE FUNCTION public.receive_interbranch_stock(p_transfer_id uuid,p_operation_id uuid) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_before numeric; v_result jsonb;
BEGIN
 IF p_operation_id IS NULL THEN RAISE EXCEPTION 'Operation identifier required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.destination_branch_id) THEN RAISE EXCEPTION 'Destination Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>r.id OR e.event_type<>'received' OR e.actor_id<>public.current_profile_id()
     THEN RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result; END IF;
 IF r.status<>'dispatched' OR r.in_transit_base<>r.dispatched_base THEN
   RAISE EXCEPTION 'Full ordinary receipt unavailable' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
   OR NOT EXISTS(SELECT 1 FROM public.swiftpress_transfer_lock_item(r.inventory_item_id) WHERE is_active)
   THEN RAISE EXCEPTION 'Active destination and item required' USING ERRCODE='P0002'; END IF;
 SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
   WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id FOR UPDATE;
 IF NOT FOUND OR v_before+r.dispatched_base>9999999999.9999 THEN RAISE EXCEPTION 'Destination balance unavailable' USING ERRCODE='22003'; END IF;
 UPDATE public.branch_inventory SET quantity_on_hand=v_before+r.dispatched_base
   WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
 INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
   quantity_after,performed_by,idempotency_key,reason,metadata)
 VALUES(r.destination_branch_id,r.inventory_item_id,'transfer_receipt',r.dispatched_base,v_before,v_before+r.dispatched_base,
   public.current_profile_id(),p_operation_id::text,'Full interbranch receipt',
   jsonb_build_object('transfer_id',r.id,'operation','full_receipt','source_branch_id',r.source_branch_id));
 UPDATE public.interbranch_stock_requests SET received_base=r.dispatched_base,status='settled' WHERE id=r.id;
 v_result:=jsonb_build_object('id',r.id,'status','settled','received_base',r.dispatched_base);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,result)
 VALUES(p_operation_id,r.id,'received',public.current_profile_id(),r.dispatched_base,v_result);
 RETURN v_result;
END $f$$definition$;
  EXECUTE $definition$CREATE OR REPLACE FUNCTION public.settle_interbranch_stock_exception(p_transfer_id uuid,p_action text,
 p_quantity_base numeric,p_operation_id uuid,p_reason text,p_evidence_reference text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_event text; v_branch uuid; v_type public.inventory_transaction_type; v_before numeric;
 v_result jsonb; v_reason text; v_evidence text;
BEGIN
 IF NOT public.is_super_admin() THEN RAISE EXCEPTION 'Super Admin required' USING ERRCODE='42501'; END IF;
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('note','writeoff','return','receive') THEN
   RAISE EXCEPTION 'Invalid exception action' USING ERRCODE='22023'; END IF;
 v_reason:=nullif(btrim(p_reason),''); v_evidence:=nullif(btrim(p_evidence_reference),'');
 IF v_reason IS NULL OR char_length(v_reason)>200 OR char_length(v_evidence)>200
   OR (p_action IN ('return','receive') AND v_evidence IS NULL) THEN
   RAISE EXCEPTION 'Reason and verified physical evidence required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
   IF e.transfer_id<>r.id OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
     OR e.evidence_reference IS DISTINCT FROM v_evidence OR e.result->>'action' IS DISTINCT FROM p_action
     OR (e.result->>'quantity_base')::numeric IS DISTINCT FROM p_quantity_base THEN
       RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
   RETURN e.result; END IF;
 IF r.status<>'dispatched' THEN RAISE EXCEPTION 'Dispatched transfer required' USING ERRCODE='PT409'; END IF;
 IF p_action='note' THEN
   IF p_quantity_base IS NOT NULL THEN RAISE EXCEPTION 'Note has no settlement quantity' USING ERRCODE='22023'; END IF;
   v_event:='exception_noted';
 ELSE
   IF p_quantity_base IS NULL OR p_quantity_base::text IN ('NaN','Infinity','-Infinity')
     OR p_quantity_base<=0 OR p_quantity_base<>round(p_quantity_base,4)
     OR p_quantity_base>r.in_transit_base
     OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND p_quantity_base<>trunc(p_quantity_base))
     THEN RAISE EXCEPTION 'Exact available in-transit quantity required' USING ERRCODE='22023'; END IF;
   IF p_action='return' THEN
     v_branch:=r.source_branch_id; v_type:='transfer_return'; v_event:='returned';
   ELSIF p_action='receive' THEN
     v_branch:=r.destination_branch_id; v_type:='transfer_receipt'; v_event:='exception_received';
   ELSE v_event:='written_off'; END IF;
   IF v_branch IS NOT NULL THEN
     IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active)
       OR NOT EXISTS(SELECT 1 FROM public.swiftpress_transfer_lock_item(r.inventory_item_id) WHERE is_active) THEN
       IF p_action='receive' THEN RAISE EXCEPTION 'Ineligible destination; stock remains in transit' USING ERRCODE='P0002'; END IF;
       v_event:='return_blocked'; v_branch:=NULL;
     END IF;
   END IF;
 END IF;
 IF v_branch IS NOT NULL THEN
   SELECT quantity_on_hand INTO v_before FROM public.branch_inventory
     WHERE branch_id=v_branch AND inventory_item_id=r.inventory_item_id FOR UPDATE;
   IF NOT FOUND OR v_before+p_quantity_base>9999999999.9999 THEN
     IF p_action='receive' THEN RAISE EXCEPTION 'Destination balance unavailable' USING ERRCODE='22003'; END IF;
     v_event:='return_blocked'; v_branch:=NULL;
   END IF;
 END IF;
 IF v_branch IS NOT NULL THEN
   UPDATE public.branch_inventory SET quantity_on_hand=v_before+p_quantity_base
     WHERE branch_id=v_branch AND inventory_item_id=r.inventory_item_id;
   INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,quantity_delta,quantity_before,
     quantity_after,performed_by,idempotency_key,reason,metadata)
   VALUES(v_branch,r.inventory_item_id,v_type,p_quantity_base,v_before,v_before+p_quantity_base,
     public.current_profile_id(),p_operation_id::text,v_reason,
     jsonb_build_object('transfer_id',r.id,'operation',p_action,'evidence_reference',v_evidence));
 END IF;
 IF v_event='returned' THEN
   UPDATE public.interbranch_stock_requests SET returned_base=returned_base+p_quantity_base,
     status=CASE WHEN r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END WHERE id=r.id;
 ELSIF v_event='exception_received' THEN
   UPDATE public.interbranch_stock_requests SET received_base=received_base+p_quantity_base,
     status=CASE WHEN r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END WHERE id=r.id;
 ELSIF v_event='written_off' THEN
   UPDATE public.interbranch_stock_requests SET written_off_base=written_off_base+p_quantity_base,
     status=CASE WHEN r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END WHERE id=r.id;
 END IF;
 v_result:=jsonb_build_object('id',r.id,'action',p_action,'event',v_event,
   'quantity_base',p_quantity_base,'status',CASE WHEN v_event IN ('returned','exception_received','written_off')
     AND r.in_transit_base=p_quantity_base THEN 'settled' ELSE 'dispatched' END,
   'in_transit_base',CASE WHEN v_event IN ('returned','exception_received','written_off')
     THEN r.in_transit_base-p_quantity_base ELSE r.in_transit_base END);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,
   reason,evidence_reference,result)
 VALUES(p_operation_id,r.id,v_event,public.current_profile_id(),
   CASE WHEN v_event IN ('returned','exception_received','written_off') THEN p_quantity_base ELSE 0 END,
   v_reason,v_evidence,v_result);
 RETURN v_result;
END $f$$definition$;
   EXECUTE $definition$RESET ROLE$definition$;
   EXECUTE $definition$REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner$definition$;
   EXECUTE $definition$REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres$definition$;
 END IF;
END $apply$;
DO $post$
DECLARE v_sigs text[]:=ARRAY['public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid)','public.dispatch_interbranch_stock(uuid,uuid)','public.receive_interbranch_stock(uuid,uuid)','public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)']; v_newbody text[]:=ARRAY['4a1cdfe260f8bb291387031f54974d3e','279fa0d220753caafae2d9d2585927ef','83a6984585260179f1cd1178967c3c36','1105c433e28761279abaa132695e992f']; i integer;
BEGIN
 IF EXISTS((SELECT * FROM pg_catalog.pg_auth_members EXCEPT SELECT * FROM mr04_memberships_before)
 UNION ALL (SELECT * FROM mr04_memberships_before EXCEPT SELECT * FROM pg_catalog.pg_auth_members))
 THEN RAISE EXCEPTION 'Role memberships changed'; END IF;
 IF has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
 THEN RAISE EXCEPTION 'Temporary transfer-owner CREATE privilege remains'; END IF;
 IF (SELECT (relacl,relrowsecurity,relforcerowsecurity) FROM pg_catalog.pg_class
     WHERE oid='public.inventory_items'::regclass)
   IS DISTINCT FROM (SELECT (relacl,relrowsecurity,relforcerowsecurity) FROM mr04_inventory_before)
 THEN RAISE EXCEPTION 'Inventory table ACL or RLS changed'; END IF;
 IF NOT has_function_privilege('swiftpress_transfer_owner','public.current_user_role()','EXECUTE')
 THEN RAISE EXCEPTION 'Authorization helper EXECUTE missing'; END IF;
 IF (SELECT rolcanlogin OR rolinherit OR rolsuper OR rolcreatedb OR rolcreaterole OR rolreplication OR rolbypassrls
     FROM pg_catalog.pg_roles WHERE rolname='swiftpress_mr03_item_lock_owner')
 THEN RAISE EXCEPTION 'Helper owner flags changed'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members
   WHERE roleid='swiftpress_mr03_item_lock_owner'::regrole AND (inherit_option OR set_option))
 THEN RAISE EXCEPTION 'MR-03 helper owner gained effective membership'; END IF;
 IF NOT has_schema_privilege('swiftpress_mr03_item_lock_owner','public','USAGE')
  OR has_schema_privilege('swiftpress_mr03_item_lock_owner','public','CREATE')
  OR NOT has_type_privilege('swiftpress_mr03_item_lock_owner','public.inventory_unit','USAGE')
  OR NOT has_column_privilege('swiftpress_mr03_item_lock_owner','public.inventory_items','reporting_unit','UPDATE')
  OR NOT has_column_privilege('swiftpress_mr03_item_lock_owner','public.inventory_items','base_unit','SELECT')
  OR NOT has_column_privilege('swiftpress_mr03_item_lock_owner','public.inventory_items','units_per_reporting_unit','SELECT')
 THEN RAISE EXCEPTION 'Helper owner minimum privileges missing'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_attribute
   WHERE attrelid='public.inventory_items'::regclass AND attnum>0 AND NOT attisdropped
   AND attname<>'reporting_unit'
   AND has_column_privilege('swiftpress_mr03_item_lock_owner','public.inventory_items',attname,'UPDATE'))
 THEN RAISE EXCEPTION 'Helper owner excessive UPDATE privilege'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_attribute
   WHERE attrelid='public.inventory_items'::regclass AND attnum>0 AND NOT attisdropped
   AND has_column_privilege('swiftpress_transfer_owner','public.inventory_items',attname,'UPDATE'))
 THEN RAISE EXCEPTION 'Direct transfer-owner inventory UPDATE found'; END IF;
 IF (SELECT md5(p.prosrc) FROM pg_catalog.pg_proc p
     WHERE p.oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure)<>
     '91b4fa1355d33a3ee536f4c1cdd20403'
 THEN RAISE EXCEPTION 'Helper source mismatch'; END IF;
 IF (SELECT pg_catalog.pg_get_userbyid(proowner) FROM pg_catalog.pg_proc
     WHERE oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure)<>'swiftpress_mr03_item_lock_owner'
  OR (SELECT NOT prosecdef OR provolatile<>'v' OR proconfig<>ARRAY['search_path=pg_catalog']::text[]
      FROM pg_catalog.pg_proc WHERE oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure)
 THEN RAISE EXCEPTION 'Helper metadata mismatch'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc p
   WHERE p.oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure
     AND p.proretset AND p.prorettype='record'::regtype
     AND p.proallargtypes=ARRAY['uuid'::regtype::oid,'public.inventory_unit'::regtype::oid,
       'public.inventory_unit'::regtype::oid,'numeric'::regtype::oid,'boolean'::regtype::oid]::oid[]
     AND p.proargmodes=ARRAY['i','t','t','t','t']::"char"[]
     AND p.proargnames=ARRAY['p_item_id','base_unit','reporting_unit','units_per_reporting_unit','is_active']::text[])
 THEN RAISE EXCEPTION 'Helper return contract mismatch'; END IF;
 IF (SELECT count(*) FROM pg_catalog.pg_proc p CROSS JOIN LATERAL pg_catalog.aclexplode(p.proacl) a
     WHERE p.oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure AND a.privilege_type='EXECUTE'
        AND a.grantee IN ('swiftpress_mr03_item_lock_owner'::regrole,'swiftpress_transfer_owner'::regrole))<>2
 OR EXISTS(SELECT 1 FROM pg_catalog.pg_proc p CROSS JOIN LATERAL pg_catalog.aclexplode(p.proacl) a
     WHERE p.oid='public.swiftpress_transfer_lock_item(uuid)'::regprocedure AND a.privilege_type='EXECUTE'
        AND a.grantee NOT IN ('swiftpress_mr03_item_lock_owner'::regrole,'swiftpress_transfer_owner'::regrole))
 THEN RAISE EXCEPTION 'Helper EXECUTE ACL mismatch'; END IF;
 FOR i IN 1..4 LOOP
  IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc p WHERE p.oid=v_sigs[i]::regprocedure
    AND md5(p.prosrc)=v_newbody[i] AND pg_catalog.pg_get_userbyid(p.proowner)='swiftpress_transfer_owner'
    AND p.prosecdef AND p.provolatile='v' AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND p.proacl=ARRAY['swiftpress_transfer_owner=X/swiftpress_transfer_owner',
                      'authenticated=X/swiftpress_transfer_owner']::aclitem[])
  THEN RAISE EXCEPTION 'Corrected RPC mismatch: %',v_sigs[i]; END IF;
 END LOOP;
 IF (SELECT count(*) FROM supabase_migrations.schema_migrations
     WHERE version IN ('20261011120000','20261011121000','20261011121001','20261011121002'))<>2
 THEN RAISE EXCEPTION 'Migration history changed'; END IF;
END $post$;
COMMIT;
