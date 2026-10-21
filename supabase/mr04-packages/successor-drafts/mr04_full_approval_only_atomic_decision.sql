-- UNVERSIONED FORWARD-ONLY DRAFT. This file is not an executable migration.
-- Requires the selected MR-04 atomic-v1 decision and notification contracts.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';

DO $preflight$
BEGIN
 IF to_regprocedure('public.decide_interbranch_stock(uuid,text,numeric,uuid,text)') IS NULL
  OR NOT EXISTS (
   SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.decide_interbranch_stock(uuid,text,numeric,uuid,text)'::pg_catalog.regprocedure
    AND pg_catalog.pg_get_userbyid(proowner)='swiftpress_transfer_owner'
    AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND md5(replace(prosrc,E'\r\n',E'\n'))='8473030273526ce68ce83e2f36c78d7d')
 THEN RAISE EXCEPTION 'Protected atomic transfer decision contract unavailable' USING ERRCODE='55000'; END IF;
 IF to_regprocedure('public.swiftpress_emit_interbranch_transfer_notification(uuid)') IS NULL
  OR NOT EXISTS (
   SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.swiftpress_emit_interbranch_transfer_notification(uuid)'::pg_catalog.regprocedure
    AND pg_catalog.pg_get_userbyid(proowner)='swiftpress_notification_owner'
    AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND md5(replace(prosrc,E'\r\n',E'\n'))='3a5714ce2adfde8a643814fe7f9bdd03')
 THEN RAISE EXCEPTION 'Protected transfer notification contract unavailable' USING ERRCODE='55000'; END IF;
END $preflight$;

DO $membership_guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.roleid
  WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option
   AND r.rolname IN ('swiftpress_transfer_owner','swiftpress_notification_owner')) THEN
  RAISE EXCEPTION 'Unexpected inherited owner authority; reconcile catalog' USING ERRCODE='55000'; END IF;
END $membership_guard$;
CREATE TEMP TABLE mr04_successor_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_catalog.pg_roles r
 LEFT JOIN pg_catalog.pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_transfer_owner','swiftpress_notification_owner');
GRANT swiftpress_transfer_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner;
SET LOCAL ROLE swiftpress_transfer_owner;

CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid,p_action text,
 p_selected_quantity numeric,p_operation_id uuid,p_reason text DEFAULT NULL) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_effective_action text; v_rows integer:=0;
BEGIN
 IF p_operation_id IS NULL OR p_action IS NULL OR p_action NOT IN ('approve','reject') THEN
  RAISE EXCEPTION 'Invalid decision' USING ERRCODE='22023'; END IF;
 v_effective_action:=p_action;
 v_reason:=nullif(btrim(p_reason),'');
 IF v_reason IS NOT NULL AND char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Invalid reason' USING ERRCODE='22023'; END IF;
 SELECT * INTO r FROM public.interbranch_stock_requests WHERE id=p_transfer_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION 'Request unavailable' USING ERRCODE='P0002'; END IF;
 IF NOT public.is_branch_admin_for(r.source_branch_id) THEN
  RAISE EXCEPTION 'Fulfilling Branch Admin required' USING ERRCODE='42501'; END IF;
 SELECT * INTO e FROM public.interbranch_stock_events WHERE operation_id=p_operation_id;
 IF FOUND THEN
  IF e.result ? 'requested_action' THEN
   IF e.transfer_id<>p_transfer_id OR e.actor_id<>public.current_profile_id()
    OR e.reason IS DISTINCT FROM v_reason
    OR e.result->>'requested_action' IS DISTINCT FROM p_action
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  ELSE
   -- Preserve replay compatibility for atomic-v1 events recorded before this successor.
   IF e.transfer_id<>p_transfer_id
    OR e.event_type<>(CASE WHEN p_action='approve' THEN 'approved' ELSE 'rejected' END)
    OR e.actor_id<>public.current_profile_id() OR e.reason IS DISTINCT FROM v_reason
    OR (p_action='approve' AND (e.result->>'selected_quantity')::numeric IS DISTINCT FROM p_selected_quantity)
    OR (p_action='reject' AND p_selected_quantity IS NOT NULL) THEN
    RAISE EXCEPTION 'Operation identifier already used' USING ERRCODE='23505'; END IF;
  END IF;
  RETURN e.result;
 END IF;
 IF r.status<>'requested' THEN RAISE EXCEPTION 'Request state changed; refresh' USING ERRCODE='PT409'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.source_branch_id AND is_active)
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=r.destination_branch_id AND is_active)
 THEN RAISE EXCEPTION 'Active branches required' USING ERRCODE='P0002'; END IF;
 IF p_action='approve' THEN
  IF p_selected_quantity IS NULL OR p_selected_quantity::text IN ('NaN','Infinity','-Infinity')
   OR p_selected_quantity<=0 OR p_selected_quantity<>trunc(p_selected_quantity)
   OR p_selected_quantity<>r.selected_quantity THEN
   RAISE EXCEPTION 'Full requested quantity required' USING ERRCODE='22023'; END IF;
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
  FOR v_stock IN SELECT branch_id,quantity_on_hand FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base THEN
   v_effective_action:='reject';
   v_base:=0;
   UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
    'requested_action','approve','rejection_code','INSUFFICIENT_STOCK',
    'rejection_reason','Insufficient fulfilling-branch stock for the full requested quantity',
    'approved_base',0,'selected_quantity',p_selected_quantity);
  ELSE
   IF v_destination_before+v_base>9999999999.9999 THEN
    RAISE EXCEPTION 'Destination balance outside supported range' USING ERRCODE='22003'; END IF;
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
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'destination_branch_id',r.destination_branch_id)),
    (r.destination_branch_id,r.inventory_item_id,'transfer_receipt',v_base,
    v_destination_before,v_destination_before+v_base,public.current_profile_id(),
    p_operation_id::text||':destination','Atomic interbranch transfer',
    jsonb_build_object('transfer_id',r.id,'operation','atomic_transfer',
     'operation_id',p_operation_id,'transaction_id',pg_catalog.txid_current(),
     'source_branch_id',r.source_branch_id));
   UPDATE public.interbranch_stock_requests
    SET approved_base=v_base,dispatched_base=v_base,received_base=v_base,status='settled'
    WHERE id=r.id;
   v_result:=jsonb_build_object('id',r.id,'status','settled','contract_version','atomic-v1',
    'requested_action','approve','approved_base',v_base,'selected_quantity',p_selected_quantity);
  END IF;
 ELSE
  IF p_selected_quantity IS NOT NULL THEN
   RAISE EXCEPTION 'Rejected request has no quantity' USING ERRCODE='22023'; END IF;
  v_base:=0;
  UPDATE public.interbranch_stock_requests SET status='rejected' WHERE id=r.id;
  v_result:=jsonb_build_object('id',r.id,'status','rejected','contract_version','atomic-v1',
   'requested_action','reject','approved_base',0,'selected_quantity',NULL);
 END IF;
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,
  quantity_base,reason,result)
 VALUES(p_operation_id,r.id,CASE WHEN v_effective_action='approve' THEN 'approved' ELSE 'rejected' END,
  public.current_profile_id(),v_base,v_reason,v_result);
 PERFORM public.swiftpress_emit_interbranch_transfer_notification(p_operation_id);
 RETURN v_result;
END $f$;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner;

GRANT swiftpress_notification_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_notification_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_emit_interbranch_transfer_notification(p_operation_id uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_decision record;
BEGIN
 SELECT r.id,r.source_branch_id,r.destination_branch_id,r.inventory_item_id,
  r.selected_unit,r.selected_quantity,r.requested_base,r.approved_base,r.status,
  e.event_type,e.actor_id,e.quantity_base,e.reason,e.result,
  s.name AS source_name,d.name AS destination_name,i.display_name AS item_name
 INTO v_decision
 FROM public.interbranch_stock_events e
 JOIN public.interbranch_stock_requests r ON r.id=e.transfer_id
 JOIN public.branches s ON s.id=r.source_branch_id
 JOIN public.branches d ON d.id=r.destination_branch_id
 JOIN public.inventory_items i ON i.id=r.inventory_item_id
 WHERE e.operation_id=p_operation_id AND e.event_type IN ('approved','rejected');
 IF NOT FOUND THEN
  RAISE EXCEPTION 'Transfer decision event unavailable' USING ERRCODE='P0002';
 END IF;
 IF (v_decision.event_type='approved' AND (v_decision.status<>'settled'
   OR v_decision.approved_base<>v_decision.quantity_base))
  OR (v_decision.event_type='rejected' AND v_decision.status<>'rejected') THEN
  RAISE EXCEPTION 'Transfer decision state mismatch' USING ERRCODE='PT409';
 END IF;
 INSERT INTO public.staff_notifications(event_id,recipient_profile_id,branch_id,event_type,
  inventory_item_id,title,body,data)
 SELECT p_operation_id,p.id,CASE WHEN p.role='super_admin' THEN v_decision.source_branch_id ELSE p.branch_id END,'interbranch_transfer_decided',v_decision.inventory_item_id,
  CASE WHEN v_decision.event_type='approved' THEN 'Interbranch stock request approved'
   ELSE 'Interbranch stock request rejected' END,
  v_decision.source_name||' '||v_decision.event_type||' the stock request from '||
   v_decision.destination_name||' for '||v_decision.item_name||'.',
  jsonb_build_object('request_id',v_decision.id,'decision',v_decision.event_type,
   'requesting_branch_id',v_decision.destination_branch_id,
   'fulfilling_branch_id',v_decision.source_branch_id,
   'inventory_item_id',v_decision.inventory_item_id,
   'quantity_base',CASE WHEN v_decision.event_type='approved' THEN v_decision.quantity_base
    ELSE v_decision.requested_base END,
   'selected_quantity',v_decision.selected_quantity,
   'decision_selected_quantity',v_decision.result->'selected_quantity',
   'selected_unit',v_decision.selected_unit,
   'deciding_actor_id',v_decision.actor_id,
   'requesting_branch_name',v_decision.destination_name,'fulfilling_branch_name',v_decision.source_name,
   'item_display_name',v_decision.item_name,'status',v_decision.status,
   'reason',v_decision.reason,'rejection_code',v_decision.result->>'rejection_code',
   'rejection_reason',v_decision.result->>'rejection_reason')
 FROM public.profiles p
 WHERE p.is_active AND (p.role='super_admin' OR (p.role='branch_admin'
  AND EXISTS(SELECT 1 FROM public.branches b WHERE b.id=p.branch_id AND b.is_active)
  AND (p.branch_id=v_decision.destination_branch_id
   OR (p.branch_id=v_decision.source_branch_id AND p.id<>v_decision.actor_id))));
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_emit_interbranch_transfer_notification(uuid)
 FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_emit_interbranch_transfer_notification(uuid)
 TO swiftpress_transfer_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_notification_owner;

DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.mr04_successor_memberships LOOP
  IF r.set_option IS NULL THEN
   EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN
   EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname);
  END IF;
 END LOOP;
END $restore$;
COMMIT;
