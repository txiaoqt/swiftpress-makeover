-- Corrected-initial MR-04 only. No migration execution is authorized by this source file.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';

-- An in-flight legacy dispatch cannot be silently converted to an atomic decision.
DO $pre$
BEGIN
 IF EXISTS(SELECT 1 FROM public.interbranch_stock_requests
  WHERE status IN ('approved','dispatched')) THEN
  RAISE EXCEPTION 'Unsettled legacy transfer requires separate resolution';
 END IF;
 IF to_regprocedure('public.swiftpress_emit_interbranch_transfer_notification(uuid)') IS NULL
  OR (SELECT pg_catalog.pg_get_userbyid(proowner)<>'swiftpress_notification_owner'
      OR NOT prosecdef OR proconfig<>ARRAY['search_path=pg_catalog']::text[]
      FROM pg_catalog.pg_proc
      WHERE oid='public.swiftpress_emit_interbranch_transfer_notification(uuid)'::regprocedure)
 THEN RAISE EXCEPTION 'Protected transfer notification contract unavailable'; END IF;
END $pre$;

-- The transfer owner has no browser table grant. A fulfilling Branch Admin may
-- access the matching requesting-branch balance only while its request is pending.
CREATE POLICY branch_inventory_atomic_transfer_select ON public.branch_inventory
 FOR SELECT TO swiftpress_transfer_owner USING (EXISTS (
  SELECT 1 FROM public.interbranch_stock_requests r
  WHERE r.status='requested' AND r.inventory_item_id=public.branch_inventory.inventory_item_id
   AND r.destination_branch_id=public.branch_inventory.branch_id
   AND public.is_branch_admin_for(r.source_branch_id)));
CREATE POLICY branch_inventory_atomic_transfer_update ON public.branch_inventory
 FOR UPDATE TO swiftpress_transfer_owner USING (EXISTS (
  SELECT 1 FROM public.interbranch_stock_requests r
  WHERE r.status='requested' AND r.inventory_item_id=public.branch_inventory.inventory_item_id
   AND r.destination_branch_id=public.branch_inventory.branch_id
   AND public.is_branch_admin_for(r.source_branch_id)))
 WITH CHECK (EXISTS (
  SELECT 1 FROM public.interbranch_stock_requests r
  WHERE r.status='requested' AND r.inventory_item_id=public.branch_inventory.inventory_item_id
   AND r.destination_branch_id=public.branch_inventory.branch_id
   AND public.is_branch_admin_for(r.source_branch_id)));
CREATE POLICY inventory_transactions_atomic_transfer_insert ON public.inventory_transactions
 FOR INSERT TO swiftpress_transfer_owner WITH CHECK (EXISTS (
  SELECT 1 FROM public.interbranch_stock_requests r
  WHERE r.status='requested' AND r.inventory_item_id=public.inventory_transactions.inventory_item_id
   AND r.destination_branch_id=public.inventory_transactions.branch_id
   AND public.is_branch_admin_for(r.source_branch_id)));

GRANT swiftpress_transfer_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid,p_action text,
 p_selected_quantity numeric,p_operation_id uuid,p_reason text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_rows integer:=0;
BEGIN
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
  RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Fulfilling Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.transfer_id<>p_transfer_id
   OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
   OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
   OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
   OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
   RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
 THEN RAISE EXCEPTION 'Active branches required' USING ERRCODE='P0002'; END IF;
 IF p_action='approve' THEN
  IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
   OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
   OR p_selected_quantity>r.selected_quantity THEN
   RAISE EXCEPTION 'Invalid approval quantity' USING ERRCODE='22023'; END IF;
  SELECT * INTO v_item FROM public.swiftpress_transfer_lock_item(r.inventory_item_id);
  IF NOT FOUND OR NOT v_item.is_active THEN
   RAISE EXCEPTION 'Active item required' USING ERRCODE='P0002'; END IF;
  IF v_item.base_unit IS DISTINCT FROM r.base_unit_snapshot
   OR v_item.reporting_unit IS DISTINCT FROM r.reporting_unit_snapshot
   OR v_item.units_per_reporting_unit IS DISTINCT FROM r.conversion_snapshot THEN
   RAISE EXCEPTION 'Inventory unit configuration changed; refresh' USING ERRCODE='PT409'; END IF;
  v_base:=p_selected_quantity*CASE WHEN r.selected_unit=r.base_unit_snapshot
   THEN 1 ELSE r.conversion_snapshot END;
  IF v_base<>round(v_base,4) OR v_base>9999999999.9999
   OR (r.base_unit_snapshot NOT IN ('meter','milliliter') AND v_base<>trunc(v_base)) THEN
   RAISE EXCEPTION 'Inexact approval conversion' USING ERRCODE='22023'; END IF;
  -- Lock both balances in stable branch order before either changes.
  FOR v_stock IN SELECT branch_id,quantity_on_hand FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base OR v_destination_before+v_base>9999999999.9999 THEN
   RAISE EXCEPTION 'Insufficient source stock or destination capacity' USING ERRCODE='22003'; END IF;
  UPDATE public.branch_inventory SET quantity_on_hand=v_source_before-v_base
   WHERE branch_id=r.source_branch_id AND inventory_item_id=r.inventory_item_id;
  UPDATE public.branch_inventory SET quantity_on_hand=v_destination_before+v_base
   WHERE branch_id=r.destination_branch_id AND inventory_item_id=r.inventory_item_id;
  INSERT INTO public.inventory_transactions(branch_id,inventory_item_id,transaction_type,
   quantity_delta,quantity_before,quantity_after,performed_by,idempotency_key,reason,metadata)
  VALUES(r.source_branch_id,r.inventory_item_id,'transfer_dispatch',-v_base,
   v_source_before,v_source_before-v_base,public.current_profile_id(),
   p_operation_id::text||':source','Atomic interbranch transfer',
   jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
    'destination_branch_id',r.destination_branch_id)),
   (r.destination_branch_id,r.inventory_item_id,'transfer_receipt',v_base,
   v_destination_before,v_destination_before+v_base,public.current_profile_id(),
   p_operation_id::text||':destination','Atomic interbranch transfer',
   jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
    'source_branch_id',r.source_branch_id));
  UPDATE public.interbranch_stock_requests
   SET approved_base=v_base,dispatched_base=v_base,received_base=v_base,status='settled'
   WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','settled','contract_version','atomic-v1',
   'approved_base',v_base,'selected_quantity',p_selected_quantity);
 ELSE
  IF p_selected_quantity IS NOT NULL THEN
   RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
  v_base:=0;
  UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
   'approved_base',0,'selected_quantity',NULL);
 END IF;
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,
  quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END,
  public.current_profile_id(),v_base,v_reason,v_result);
 -- An exception here rolls back request, both balances, both ledger rows, and history.
 PERFORM public.swiftpress_emit_interbranch_transfer_notification(p_operation_id);
 RETURN v_result;
END $f$;

CREATE OR REPLACE FUNCTION public.cancel_interbranch_stock(p_transfer_id uuid,p_operation_id uuid,
 p_reason text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_reason text; v_result jsonb;
BEGIN
 IF p_operation_id IS NULL THEN RAISE EXCEPTION 'Operation identifier required' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.destination_branch_id) THEN
  RAISE EXCEPTION 'Requesting Branch Admin required' USING ERRCODE='42501'; END IF;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.transfer_id<>r.id OR e.event_type<>'cancelled'
   OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason THEN
   RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN
  RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 UPDATE public.interbranch_stock_requests SET status='cancelled' WHERE id=r.id;
 v_result:=jsonb_build_object('id',r.id,'status','cancelled');
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,reason,result)
 VALUES(p_operation_id,r.id,'cancelled',public.current_profile_id(),v_reason,v_result);
 RETURN v_result;
END $f$;

-- Old multi-step mutations remain in historical SQL, but have no browser EXECUTE.
REVOKE EXECUTE ON FUNCTION public.dispatch_interbranch_stock(uuid,uuid),
 public.receive_interbranch_stock(uuid,uuid),
 public.settle_interbranch_stock_exception(uuid,text,numeric,uuid,text,text)
 FROM authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;
REVOKE swiftpress_transfer_owner FROM postgres;
COMMIT;
