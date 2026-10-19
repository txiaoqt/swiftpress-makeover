-- UNVERSIONED / NON-EXECUTABLE DRAFT — MR04-NOTIFY-REQUEST-V1.
-- Requires the effective corrected MR-04 request/event tables and notification contract.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';

DO $preflight$
BEGIN
 IF to_regclass('public.interbranch_stock_requests') IS NULL
  OR to_regclass('public.interbranch_stock_events') IS NULL
  OR to_regclass('public.staff_notifications') IS NULL
  OR to_regrole('swiftpress_notification_owner') IS NULL
 THEN RAISE EXCEPTION 'MR-04 notification prerequisites unavailable' USING ERRCODE='55000'; END IF;
END $preflight$;

ALTER TABLE public.staff_notifications DROP CONSTRAINT staff_notifications_event_type_check;
ALTER TABLE public.staff_notifications ADD CONSTRAINT staff_notifications_event_type_check
 CHECK(event_type IN ('tarpaulin_approved','tarpaulin_changes_requested',
  'inventory_low_stock','inventory_out_of_stock','global_configuration_changed',
  'interbranch_transfer_requested','interbranch_transfer_decided'));

GRANT swiftpress_notification_owner TO postgres WITH INHERIT FALSE, SET TRUE;
GRANT CREATE ON SCHEMA public TO swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_notification_owner;
CREATE FUNCTION public.swiftpress_emit_interbranch_request_notification() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_request record;
BEGIN
 IF NEW.event_type<>'requested' THEN RETURN NEW; END IF;
 SELECT r.id,r.source_branch_id,r.destination_branch_id,r.inventory_item_id,r.requested_by,
  r.selected_unit,r.selected_quantity,r.requested_base,s.name source_name,d.name destination_name,
  i.display_name item_name
 INTO STRICT v_request
 FROM public.interbranch_stock_requests r
 JOIN public.branches s ON s.id=r.source_branch_id
 JOIN public.branches d ON d.id=r.destination_branch_id
 JOIN public.inventory_items i ON i.id=r.inventory_item_id
 WHERE r.id=NEW.transfer_id;
 IF NEW.operation_id IS DISTINCT FROM v_request.id OR NEW.actor_id IS DISTINCT FROM v_request.requested_by
  OR NEW.quantity_base IS DISTINCT FROM v_request.requested_base THEN
  RAISE EXCEPTION 'Transfer request event snapshot mismatch' USING ERRCODE='PT409';
 END IF;
 INSERT INTO public.staff_notifications(event_id,recipient_profile_id,branch_id,event_type,
  inventory_item_id,title,body,data)
 SELECT NEW.operation_id,p.id,v_request.source_branch_id,'interbranch_transfer_requested',
  v_request.inventory_item_id,'Interbranch stock requested',
  v_request.destination_name||' requested stock from '||v_request.source_name||' for '||v_request.item_name||'.',
  jsonb_build_object('request_id',v_request.id,'requesting_branch_id',v_request.destination_branch_id,
   'fulfilling_branch_id',v_request.source_branch_id,'inventory_item_id',v_request.inventory_item_id,
   'quantity_base',v_request.requested_base,'selected_quantity',v_request.selected_quantity,
   'selected_unit',v_request.selected_unit,'requesting_actor_id',v_request.requested_by)
 FROM public.profiles p
 WHERE p.is_active AND ((p.role='branch_admin' AND p.branch_id=v_request.source_branch_id
   AND EXISTS(SELECT 1 FROM public.branches b WHERE b.id=p.branch_id AND b.is_active))
  OR p.role='super_admin')
 ON CONFLICT(event_id,recipient_profile_id) DO NOTHING;
 IF EXISTS(SELECT 1 FROM public.staff_notifications n WHERE n.event_id=NEW.operation_id
   AND (n.branch_id IS DISTINCT FROM v_request.source_branch_id
    OR n.event_type<>'interbranch_transfer_requested' OR n.inventory_item_id IS DISTINCT FROM v_request.inventory_item_id
    OR n.data->>'request_id' IS DISTINCT FROM v_request.id::text))
  OR EXISTS(SELECT 1 FROM public.profiles p WHERE p.is_active
   AND ((p.role='branch_admin' AND p.branch_id=v_request.source_branch_id
     AND EXISTS(SELECT 1 FROM public.branches b WHERE b.id=p.branch_id AND b.is_active)) OR p.role='super_admin')
   AND NOT EXISTS(SELECT 1 FROM public.staff_notifications n
    WHERE n.event_id=NEW.operation_id AND n.recipient_profile_id=p.id)) THEN
  RAISE EXCEPTION 'Transfer request notification replay mismatch' USING ERRCODE='PT409';
 END IF;
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_emit_interbranch_request_notification()
 FROM PUBLIC,anon,authenticated,service_role,postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_notification_owner;
REVOKE swiftpress_notification_owner FROM postgres;

CREATE TRIGGER mr04_request_created_notification AFTER INSERT ON public.interbranch_stock_events
 FOR EACH ROW WHEN (NEW.event_type='requested')
 EXECUTE FUNCTION public.swiftpress_emit_interbranch_request_notification();
COMMIT;
