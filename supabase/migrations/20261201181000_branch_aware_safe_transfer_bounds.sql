-- Corrections #1: branch-aware safe transfer request bounds.
-- Compatible successor only; no historical migrations, stocks or events are rewritten.
-- This candidate MUST pass fresh disposable database tests and architecture review before deployment.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='45s';

DO $preflight$
BEGIN
  IF current_user <> 'postgres'
   OR to_regprocedure('public.decide_interbranch_stock(uuid,text,numeric,uuid,text)') IS NULL
   OR to_regprocedure('public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid,text)') IS NULL
   OR to_regprocedure('public.get_interbranch_stock_request_catalog()') IS NULL
   OR to_regprocedure('swiftpress_transfer_batches.enforce_minimum()') IS NULL
   OR to_regrole('swiftpress_transfer_owner') IS NULL
   OR to_regrole('swiftpress_registered_order_owner') IS NULL
   OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.decide_interbranch_stock(uuid,text,numeric,uuid,text)')) IS DISTINCT FROM 'swiftpress_transfer_owner'
   OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.get_interbranch_stock_request_catalog()')) IS DISTINCT FROM 'swiftpress_registered_order_owner'
   OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('swiftpress_transfer_batches.enforce_minimum()')) IS DISTINCT FROM 'swiftpress_transfer_owner'
   OR to_regprocedure('swiftpress_transfer_batches.minimum_quantity_for_branch(uuid,uuid)') IS NOT NULL
   OR to_regprocedure('public.get_interbranch_stock_request_availability(uuid)') IS NOT NULL
  THEN RAISE EXCEPTION 'Safe transfer migration prerequisite mismatch; stop for architecture review' USING ERRCODE='55000';
  END IF;
END $preflight$;

-- Preserve the established transaction-scoped privileged-ownership pattern.
GRANT swiftpress_transfer_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT swiftpress_registered_order_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner,swiftpress_registered_order_owner;
SET LOCAL ROLE swiftpress_transfer_owner;

-- The new helper uses only the requesting branch's configured threshold.
-- This intentionally replaces the global-max policy for NEW requests only.
CREATE FUNCTION swiftpress_transfer_batches.minimum_quantity_for_branch(p_item uuid,p_destination uuid)
RETURNS numeric LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $minimum$
DECLARE v_threshold numeric; v_conversion numeric;
BEGIN
  SELECT b.minimum_threshold,
    CASE WHEN i.reporting_unit IS NULL OR i.reporting_unit=i.base_unit THEN 1
      ELSE i.units_per_reporting_unit END
  INTO v_threshold,v_conversion
  FROM public.branch_inventory b JOIN public.inventory_items i ON i.id=b.inventory_item_id
  JOIN public.branches branch ON branch.id=b.branch_id
  WHERE b.branch_id=p_destination AND b.inventory_item_id=p_item AND i.is_active AND branch.is_active;
  IF NOT FOUND OR v_threshold IS NULL OR v_conversion IS NULL OR v_conversion<=0 THEN
    RAISE EXCEPTION 'Requesting branch threshold unavailable' USING ERRCODE='P0002';
  END IF;
  RETURN greatest(1,ceil(v_threshold/v_conversion));
END $minimum$;
REVOKE ALL ON FUNCTION swiftpress_transfer_batches.minimum_quantity_for_branch(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION swiftpress_transfer_batches.minimum_quantity_for_branch(uuid,uuid) TO swiftpress_registered_order_owner;

-- The existing insert trigger also protects the legacy single-item RPC.
-- Source balance locking follows the existing item lock and never reserves stock.
CREATE OR REPLACE FUNCTION swiftpress_transfer_batches.enforce_minimum()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $check$
DECLARE v_source numeric; v_source_threshold numeric; v_dest_threshold numeric;
  v_conversion numeric; v_min numeric; v_max numeric; v_item record;
BEGIN
  SELECT base_unit,reporting_unit,units_per_reporting_unit,is_active INTO v_item
    FROM public.inventory_items WHERE id=NEW.inventory_item_id;
  IF NOT FOUND OR NOT v_item.is_active
    OR (NEW.selected_unit IS DISTINCT FROM v_item.base_unit AND
        NEW.selected_unit IS DISTINCT FROM v_item.reporting_unit)
  THEN RAISE EXCEPTION 'Active request item or unit unavailable' USING ERRCODE='P0002'; END IF;
  v_conversion:=CASE WHEN NEW.selected_unit=v_item.base_unit THEN 1 ELSE v_item.units_per_reporting_unit END;
  IF v_conversion IS NULL OR v_conversion<=0 THEN RAISE EXCEPTION 'Invalid request conversion' USING ERRCODE='22023'; END IF;
  SELECT quantity_on_hand,minimum_threshold INTO v_source,v_source_threshold
    FROM public.branch_inventory
    WHERE branch_id=NEW.source_branch_id AND inventory_item_id=NEW.inventory_item_id FOR UPDATE;
  IF NOT FOUND THEN RAISE EXCEPTION 'Source branch inventory unavailable' USING ERRCODE='P0002'; END IF;
  SELECT minimum_threshold INTO v_dest_threshold FROM public.branch_inventory
    WHERE branch_id=NEW.destination_branch_id AND inventory_item_id=NEW.inventory_item_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Requesting branch inventory unavailable' USING ERRCODE='P0002'; END IF;
  v_min:=greatest(1,ceil(v_dest_threshold/v_conversion));
  v_max:=greatest(0,floor((v_source-v_source_threshold-v_conversion)/v_conversion));
  IF v_source<=v_source_threshold THEN
    RAISE EXCEPTION 'Source item is already low or out of stock' USING ERRCODE='22023'; END IF;
  IF NEW.selected_quantity<v_min OR NEW.requested_base<v_min*v_conversion THEN
    RAISE EXCEPTION 'Requested quantity is below requesting branch minimum' USING ERRCODE='22023'; END IF;
  IF v_max<v_min OR NEW.selected_quantity>v_max OR NEW.requested_base>v_max*v_conversion THEN
    RAISE EXCEPTION 'Requested quantity exceeds safely transferable stock' USING ERRCODE='22023'; END IF;
  RETURN NEW;
END $check$;

-- Source availability is scoped to active receiving Branch Admins only.
-- Hidden threshold and safety allowance are used internally, never returned.
CREATE FUNCTION public.get_interbranch_stock_request_availability(p_source_branch_id uuid)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $availability$
DECLARE v_destination uuid:=public.current_branch_id();
BEGIN
  IF p_source_branch_id IS NULL OR NOT public.is_branch_admin_for(v_destination) THEN
    RAISE EXCEPTION 'Receiving Branch Admin required' USING ERRCODE='42501'; END IF;
  IF p_source_branch_id=v_destination OR NOT EXISTS(
    SELECT 1 FROM public.branches WHERE id=p_source_branch_id AND is_active) THEN
    RAISE EXCEPTION 'Eligible distinct source branch required' USING ERRCODE='22023'; END IF;
  RETURN jsonb_build_object('source_branch_id',p_source_branch_id,
    'items',coalesce((
      SELECT jsonb_agg(jsonb_build_object(
        'item_id',i.id,
        'source_stock',round(s.quantity_on_hand/c.conversion,4),
        'max_request_quantity',greatest(0,floor(
          (s.quantity_on_hand-s.minimum_threshold-c.conversion)/c.conversion)),
        'min_request_quantity',greatest(1,ceil(d.minimum_threshold/c.conversion)),
        'source_status',CASE WHEN s.quantity_on_hand=0 THEN 'out_of_stock'
          WHEN s.quantity_on_hand<=s.minimum_threshold THEN 'low_stock'
          ELSE 'in_stock' END) ORDER BY i.display_name,i.id)
      FROM public.inventory_items i
      JOIN public.branch_inventory s ON s.inventory_item_id=i.id AND s.branch_id=p_source_branch_id
      JOIN public.branch_inventory d ON d.inventory_item_id=i.id AND d.branch_id=v_destination
      CROSS JOIN LATERAL (SELECT CASE WHEN i.reporting_unit IS NULL OR i.reporting_unit=i.base_unit
         THEN 1 ELSE i.units_per_reporting_unit END AS conversion) c
      WHERE i.is_active AND c.conversion>0
    ),'[]'::jsonb));
END $availability$;
REVOKE ALL ON FUNCTION public.get_interbranch_stock_request_availability(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_interbranch_stock_request_availability(uuid) TO authenticated;

-- Replace the existing protected approval function with only the safe-source
-- threshold condition; all status, history, notification and replay logic stays unchanged.
CREATE OR REPLACE FUNCTION public.decide_interbranch_stock(p_transfer_id uuid, p_action text, p_selected_quantity numeric, p_operation_id uuid, p_reason text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE r public.interbranch_stock_requests%ROWTYPE; e public.interbranch_stock_events%ROWTYPE;
 v_item record; v_stock record; v_source_before numeric; v_destination_before numeric;
 v_base numeric; v_result jsonb; v_reason text; v_effective_action text; v_rows integer:=0;
 v_source_threshold numeric;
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
  FOR v_stock IN SELECT branch_id,quantity_on_hand,minimum_threshold FROM public.branch_inventory
   WHERE inventory_item_id=r.inventory_item_id
    AND branch_id IN (r.source_branch_id,r.destination_branch_id)
   ORDER BY branch_id FOR UPDATE LOOP
   v_rows:=v_rows+1;
   IF v_stock.branch_id=r.source_branch_id THEN v_source_before:=v_stock.quantity_on_hand;
    v_source_threshold:=v_stock.minimum_threshold;
   ELSE v_destination_before:=v_stock.quantity_on_hand; END IF;
  END LOOP;
  IF v_rows<>2 THEN RAISE EXCEPTION 'Both branch balances required' USING ERRCODE='P0002'; END IF;
  IF v_source_before<v_base OR v_source_threshold IS NULL
    OR v_source_before-v_base<v_source_threshold+
      (CASE WHEN r.selected_unit=r.base_unit_snapshot THEN 1 ELSE r.conversion_snapshot END) THEN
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
END $function$;

RESET ROLE;
SET LOCAL ROLE swiftpress_registered_order_owner;
-- Preserve branch catalog shape; replace only the minimum calculation.
CREATE OR REPLACE FUNCTION public.get_interbranch_stock_request_catalog()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF NOT public.is_branch_admin_for(public.current_branch_id()) THEN
    RAISE EXCEPTION 'Active receiving Branch Admin required' USING ERRCODE='42501';
  END IF;
  RETURN jsonb_build_object(
    'branches',coalesce((SELECT jsonb_agg(jsonb_build_object('id',id,'name',name) ORDER BY name,id)
      FROM public.branches WHERE is_active),'[]'::jsonb),
    'items',coalesce((SELECT jsonb_agg(jsonb_build_object(
      'id',i.id,'name',i.display_name,'base_unit',i.base_unit,
      'reporting_unit',i.reporting_unit,'conversion',i.units_per_reporting_unit,
      'min_request_quantity',swiftpress_transfer_batches.minimum_quantity_for_branch(i.id,public.current_branch_id()))
      ORDER BY i.display_name,i.id) FROM public.inventory_items i WHERE i.is_active
        AND EXISTS(SELECT 1 FROM public.branch_inventory b
          WHERE b.branch_id=public.current_branch_id() AND b.inventory_item_id=i.id)),'[]'::jsonb));
END $function$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner,swiftpress_registered_order_owner;
REVOKE swiftpress_transfer_owner FROM postgres GRANTED BY postgres;
REVOKE swiftpress_registered_order_owner FROM postgres GRANTED BY postgres;

DO $verify$
BEGIN
 IF has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
   OR has_schema_privilege('swiftpress_registered_order_owner','public','CREATE')
   OR has_function_privilege('anon','public.get_interbranch_stock_request_availability(uuid)','EXECUTE')
   OR NOT has_function_privilege('authenticated','public.get_interbranch_stock_request_availability(uuid)','EXECUTE')
   OR has_function_privilege('authenticated','swiftpress_transfer_batches.minimum_quantity_for_branch(uuid,uuid)','EXECUTE')
   OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.decide_interbranch_stock(uuid,text,numeric,uuid,text)')) IS DISTINCT FROM 'swiftpress_transfer_owner'
   OR (SELECT pg_get_userbyid(proowner) FROM pg_proc WHERE oid=to_regprocedure('public.get_interbranch_stock_request_catalog()')) IS DISTINCT FROM 'swiftpress_registered_order_owner'
 THEN RAISE EXCEPTION 'Safe transfer postflight failed' USING ERRCODE='55000'; END IF;
END $verify$;
NOTIFY pgrst, 'reload schema';
COMMIT;
