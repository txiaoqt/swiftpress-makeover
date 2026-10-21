-- Corrected-initial MR-04 only. The existing five event types and their producers are unchanged.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';

ALTER TABLE public.staff_notifications DROP CONSTRAINT staff_notifications_event_type_check;
ALTER TABLE public.staff_notifications ADD CONSTRAINT staff_notifications_event_type_check
 CHECK(event_type IN ('tarpaulin_approved','tarpaulin_changes_requested',
  'inventory_low_stock','inventory_out_of_stock','global_configuration_changed',
  'interbranch_transfer_decided'));

GRANT SELECT ON public.interbranch_stock_requests,public.interbranch_stock_events
 TO swiftpress_notification_owner;
GRANT USAGE ON TYPE public.inventory_unit TO swiftpress_notification_owner;
CREATE POLICY interbranch_request_notification_read ON public.interbranch_stock_requests
 FOR SELECT TO swiftpress_notification_owner USING(true);
CREATE POLICY interbranch_event_notification_read ON public.interbranch_stock_events
 FOR SELECT TO swiftpress_notification_owner USING(true);

GRANT swiftpress_notification_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_notification_owner;
CREATE FUNCTION public.swiftpress_emit_interbranch_transfer_notification(p_operation_id uuid)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_decision record;
BEGIN
 SELECT r.id,r.source_branch_id,r.destination_branch_id,r.inventory_item_id,
  r.selected_unit,r.selected_quantity,r.requested_base,r.approved_base,r.status,
  e.event_type,e.actor_id,e.quantity_base,e.result,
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
 SELECT p_operation_id,p.id,p.branch_id,'interbranch_transfer_decided',v_decision.inventory_item_id,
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
   'deciding_actor_id',v_decision.actor_id)
 FROM public.profiles p
 JOIN public.branches b ON b.id=p.branch_id AND b.is_active
 WHERE p.is_active AND p.role='branch_admin'
  AND (p.branch_id=v_decision.destination_branch_id
   OR (p.branch_id=v_decision.source_branch_id AND p.id<>v_decision.actor_id));
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_emit_interbranch_transfer_notification(uuid)
 FROM PUBLIC,anon,authenticated,service_role,postgres;
GRANT EXECUTE ON FUNCTION public.swiftpress_emit_interbranch_transfer_notification(uuid)
 TO swiftpress_transfer_owner;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_notification_owner;
REVOKE swiftpress_notification_owner FROM postgres;
COMMIT;
