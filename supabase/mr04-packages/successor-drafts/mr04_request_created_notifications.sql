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
 IF to_regprocedure('public.swiftpress_emit_interbranch_request_notification()') IS NOT NULL
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_constraint
   WHERE conrelid='public.staff_notifications'::regclass AND conname='staff_notifications_event_type_check'
    AND contype='c' AND convalidated
    AND (SELECT array_agg(x[1] ORDER BY x[1]) FROM regexp_matches(pg_get_constraintdef(oid),
      '''([a-z_]+)''','g') x)=ARRAY['global_configuration_changed','interbranch_transfer_decided',
      'inventory_low_stock','inventory_out_of_stock','tarpaulin_approved','tarpaulin_changes_requested']) THEN
  RAISE EXCEPTION 'MR-04 request notification lineage mismatch' USING ERRCODE='55000'; END IF;
END $preflight$;

ALTER TABLE public.staff_notifications DROP CONSTRAINT staff_notifications_event_type_check;
ALTER TABLE public.staff_notifications ADD CONSTRAINT staff_notifications_event_type_check
 CHECK(event_type IN ('tarpaulin_approved','tarpaulin_changes_requested',
  'inventory_low_stock','inventory_out_of_stock','global_configuration_changed',
  'interbranch_transfer_requested','interbranch_transfer_decided'));

DO $membership_guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.roleid
  WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option
   AND r.rolname IN ('swiftpress_notification_owner')) THEN
  RAISE EXCEPTION 'Unexpected inherited owner authority; reconcile catalog' USING ERRCODE='55000'; END IF;
END $membership_guard$;
CREATE TEMP TABLE mr04_successor_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option,
  pg_catalog.has_schema_privilege(r.oid,'public','CREATE') AS had_schema_create
 FROM pg_catalog.pg_roles r
 LEFT JOIN pg_catalog.pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_notification_owner');
GRANT swiftpress_notification_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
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
   'selected_unit',v_request.selected_unit,'requesting_actor_id',v_request.requested_by,
   'requesting_branch_name',v_request.destination_name,'fulfilling_branch_name',v_request.source_name,
   'item_display_name',v_request.item_name,'status','requested')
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
-- CREATE TRIGGER checks the installer's EXECUTE, independently of SET authority.
GRANT EXECUTE ON FUNCTION public.swiftpress_emit_interbranch_request_notification() TO postgres;
RESET ROLE;


CREATE TRIGGER mr04_request_created_notification AFTER INSERT ON public.interbranch_stock_events
 FOR EACH ROW WHEN (NEW.event_type='requested')
 EXECUTE FUNCTION public.swiftpress_emit_interbranch_request_notification();
SET LOCAL ROLE swiftpress_notification_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_emit_interbranch_request_notification() FROM postgres;
RESET ROLE;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.mr04_successor_memberships LOOP
  IF NOT r.had_schema_create THEN
   EXECUTE format('REVOKE CREATE ON SCHEMA public FROM %I',r.rolname);
  END IF;
  IF r.set_option IS NULL THEN
   EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN
   EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname);
  END IF;
 END LOOP;
END $restore$;
COMMIT;
