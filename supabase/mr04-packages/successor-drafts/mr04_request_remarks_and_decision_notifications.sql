-- UNVERSIONED MR04-REMARKS-ATTRIBUTION-V1. No migration version allocated.
-- Requires accepted corrected item-lock request + full-only decision + request notifications.
-- Coordinated quiesced application/database cutover is mandatory; see README.
BEGIN;
SET LOCAL lock_timeout='3s';SET LOCAL statement_timeout='60s';
SET LOCAL search_path=pg_catalog,pg_temp;
DO $preflight$
BEGIN
 IF current_user<>'postgres' OR session_user<>'postgres'
 OR to_regprocedure('public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid,text)') IS NOT NULL
 OR NOT EXISTS(SELECT FROM pg_proc WHERE oid=to_regprocedure('public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid)')
  AND proowner='swiftpress_transfer_owner'::regrole AND prosecdef AND provolatile='v'
  AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND proacl=ARRAY['swiftpress_transfer_owner=X/swiftpress_transfer_owner','authenticated=X/swiftpress_transfer_owner']::aclitem[]
  AND md5(replace(prosrc,E'\r\n',E'\n'))='4a1cdfe260f8bb291387031f54974d3e')
 OR NOT EXISTS(SELECT FROM pg_proc WHERE oid=to_regprocedure('public.swiftpress_emit_interbranch_transfer_notification(uuid)')
  AND proowner='swiftpress_notification_owner'::regrole AND prosecdef AND provolatile='v'
  AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND proacl=ARRAY['swiftpress_notification_owner=X/swiftpress_notification_owner','swiftpress_transfer_owner=X/swiftpress_notification_owner']::aclitem[]
  AND md5(replace(prosrc,E'\r\n',E'\n'))='1c03ef03f99ab03f95e8fc99f843084e')
 OR NOT EXISTS(SELECT FROM pg_proc WHERE oid=to_regprocedure('public.swiftpress_emit_interbranch_request_notification()')
  AND proowner='swiftpress_notification_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND md5(replace(prosrc,E'\r\n',E'\n'))='5ee9c0a76c9fc3a6c2cc876495d8262a')
 OR NOT EXISTS(SELECT FROM pg_trigger WHERE tgrelid='public.interbranch_stock_events'::regclass AND tgname='mr04_request_created_notification' AND tgenabled='O')
 OR has_schema_privilege('swiftpress_transfer_owner','public','CREATE')
 OR has_schema_privilege('swiftpress_notification_owner','public','CREATE')
 THEN RAISE EXCEPTION 'MR04 remarks/attribution accepted predecessor mismatch' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT FROM pg_roles WHERE rolname IN ('swiftpress_transfer_owner','swiftpress_notification_owner')
  AND (rolcanlogin OR rolinherit OR rolsuper OR rolcreaterole OR rolcreatedb OR rolreplication OR rolbypassrls))
 OR EXISTS(SELECT FROM pg_auth_members WHERE
  (roleid IN ('swiftpress_transfer_owner'::regrole,'swiftpress_notification_owner'::regrole)
   AND (member<>'postgres'::regrole OR inherit_option OR set_option
     OR grantor NOT IN ('postgres'::regrole,'supabase_admin'::regrole)))
  OR member IN ('swiftpress_transfer_owner'::regrole,'swiftpress_notification_owner'::regrole))
 THEN RAISE EXCEPTION 'Unexpected protected MR04 owner authority' USING ERRCODE='55000'; END IF;
END $preflight$;
CREATE TEMP TABLE mr04_final_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE mr04_final_schema ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
CREATE TEMP TABLE mr04_final_procs ON COMMIT DROP AS SELECT oid,to_jsonb(p) metadata FROM pg_proc p;
CREATE TEMP TABLE mr04_final_triggers ON COMMIT DROP AS SELECT oid,to_jsonb(t) metadata FROM pg_trigger t;
DO $owners$
DECLARE r name;b record;
BEGIN
 FOREACH r IN ARRAY ARRAY['swiftpress_transfer_owner','swiftpress_notification_owner']::name[] LOOP
  SELECT * INTO b FROM mr04_final_members WHERE roleid=r::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole;
  EXECUTE format('GRANT %I TO postgres WITH ADMIN %s, INHERIT %s, SET TRUE GRANTED BY postgres',r,
   CASE WHEN b.admin_option THEN 'TRUE' ELSE 'FALSE' END,CASE WHEN b.inherit_option THEN 'TRUE' ELSE 'FALSE' END);
 END LOOP;
END $owners$;
GRANT CREATE ON SCHEMA public TO swiftpress_transfer_owner,swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_transfer_owner;
CREATE OR REPLACE FUNCTION public.request_interbranch_stock(p_source_branch_id uuid,p_item_id uuid,
  p_unit public.inventory_unit,p_quantity numeric,p_request_id uuid,p_reason text) RETURNS jsonb
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_destination uuid; v_item record; v_base numeric; v_existing public.interbranch_stock_requests%ROWTYPE; v_result jsonb; v_reason text; v_previous_reason text; v_event_type text;
BEGIN
 v_destination:=public.current_branch_id();
 IF p_request_id IS NULL OR p_item_id IS NULL OR p_source_branch_id IS NULL OR
    NOT public.is_branch_admin_for(v_destination) THEN RAISE EXCEPTION 'Receiving Branch Admin required' USING ERRCODE='42501'; END IF;
 -- Match server String.trim(), including tabs/newlines and Unicode whitespace.
 v_reason:=nullif(btrim(p_reason,E' \t\n\r'||chr(11)||chr(12)||U&'\00A0\1680\2000\2001\2002\2003\2004\2005\2006\2007\2008\2009\200A\2028\2029\202F\205F\3000\FEFF'),'');
 IF v_reason IS NULL OR char_length(v_reason)>200 THEN
  RAISE EXCEPTION 'Request reason must be 1-200 characters' USING ERRCODE='22023'; END IF;
 SELECT * INTO v_existing FROM public.interbranch_stock_requests WHERE id=p_request_id FOR UPDATE;
 IF FOUND THEN
   IF v_existing.requested_by IS DISTINCT FROM public.current_profile_id()
     OR v_existing.source_branch_id IS DISTINCT FROM p_source_branch_id
     OR v_existing.destination_branch_id IS DISTINCT FROM v_destination
     OR v_existing.inventory_item_id IS DISTINCT FROM p_item_id
     OR v_existing.selected_unit IS DISTINCT FROM p_unit
     OR v_existing.selected_quantity IS DISTINCT FROM p_quantity THEN
       RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
   SELECT result,reason,event_type INTO v_result,v_previous_reason,v_event_type FROM public.interbranch_stock_events WHERE operation_id=p_request_id;
   IF NOT FOUND OR v_event_type IS DISTINCT FROM 'requested' OR v_previous_reason IS DISTINCT FROM v_reason THEN
    RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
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
 SELECT result,reason,event_type INTO v_result,v_previous_reason,v_event_type FROM public.interbranch_stock_events WHERE operation_id=p_request_id;
 IF FOUND THEN
  IF v_event_type IS DISTINCT FROM 'requested' OR v_previous_reason IS DISTINCT FROM v_reason THEN
   RAISE EXCEPTION 'Request identifier already used' USING ERRCODE='23505'; END IF;
  RETURN v_result; END IF;
 v_result:=jsonb_build_object('id',p_request_id,'status','requested','requested_base',v_base);
 INSERT INTO public.interbranch_stock_events(operation_id,transfer_id,event_type,actor_id,quantity_base,reason,result)
 VALUES(p_request_id,p_request_id,'requested',public.current_profile_id(),v_base,v_reason,v_result);
 RETURN v_result;
END $f$;
REVOKE ALL ON FUNCTION public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid,text) FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid,text) TO authenticated;
-- Preserve old definition/internal owner dependencies and history, close browser bypass.
REVOKE EXECUTE ON FUNCTION public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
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
 SELECT p_operation_id,p.id,CASE WHEN p.role='super_admin' THEN v_decision.destination_branch_id ELSE p.branch_id END,'interbranch_transfer_decided',v_decision.inventory_item_id,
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

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_transfer_owner,swiftpress_notification_owner;
DO $restore$
DECLARE r name;b record;
BEGIN
 FOREACH r IN ARRAY ARRAY['swiftpress_transfer_owner','swiftpress_notification_owner']::name[] LOOP
  SELECT * INTO b FROM mr04_final_members WHERE roleid=r::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole;
  IF NOT FOUND THEN EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r);
  ELSE EXECUTE format('GRANT %I TO postgres WITH ADMIN %s, INHERIT %s, SET %s GRANTED BY postgres',r,
   CASE WHEN b.admin_option THEN 'TRUE' ELSE 'FALSE' END,CASE WHEN b.inherit_option THEN 'TRUE' ELSE 'FALSE' END,CASE WHEN b.set_option THEN 'TRUE' ELSE 'FALSE' END);END IF;
 END LOOP;
END $restore$;
DO $verify$
BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM mr04_final_members) UNION ALL(SELECT * FROM mr04_final_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS((SELECT oid,nspacl FROM pg_namespace EXCEPT SELECT * FROM mr04_final_schema) UNION ALL(SELECT * FROM mr04_final_schema EXCEPT SELECT oid,nspacl FROM pg_namespace))
 OR EXISTS((SELECT oid,to_jsonb(t) FROM pg_trigger t EXCEPT SELECT * FROM mr04_final_triggers) UNION ALL(SELECT * FROM mr04_final_triggers EXCEPT SELECT oid,to_jsonb(t) FROM pg_trigger t))
 OR EXISTS(SELECT FROM mr04_final_procs b FULL JOIN pg_proc p USING(oid) WHERE
  CASE WHEN b.oid IS NULL THEN p.oid IS DISTINCT FROM to_regprocedure('public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid,text)')
   WHEN p.oid='public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid)'::regprocedure THEN b.metadata-'proacl' IS DISTINCT FROM to_jsonb(p)-'proacl'
   WHEN p.oid='public.swiftpress_emit_interbranch_transfer_notification(uuid)'::regprocedure THEN b.metadata-'prosrc' IS DISTINCT FROM to_jsonb(p)-'prosrc'
   ELSE b.metadata IS DISTINCT FROM to_jsonb(p) END)
 THEN RAISE EXCEPTION 'MR04 preservation/state restoration failed' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT FROM unnest(ARRAY['anon','authenticated','service_role']) r WHERE has_function_privilege(r,'public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid)','EXECUTE'))
 OR NOT EXISTS(SELECT FROM pg_proc WHERE oid='public.request_interbranch_stock(uuid,uuid,public.inventory_unit,numeric,uuid,text)'::regprocedure
  AND proowner='swiftpress_transfer_owner'::regrole AND prosecdef AND provolatile='v' AND proconfig=ARRAY['search_path=pg_catalog']::text[]
  AND md5(replace(prosrc,E'\r\n',E'\n'))='e38373d45d2cd6d45a7886d54289da31'
  AND proacl=ARRAY['swiftpress_transfer_owner=X/swiftpress_transfer_owner','authenticated=X/swiftpress_transfer_owner']::aclitem[])
 OR (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.swiftpress_emit_interbranch_transfer_notification(uuid)'::regprocedure)<>'606bab3260a0567af46b38bf81547a01'
 THEN RAISE EXCEPTION 'MR04 final request/notification contract failed' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
