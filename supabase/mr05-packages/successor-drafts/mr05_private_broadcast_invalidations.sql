-- UNVERSIONED / NON-EXECUTABLE FORWARD-ONLY SUCCESSOR CANDIDATE â€” MR05-A.
-- Preserves approved SQL body from 20261012120000_mr05_private_broadcast_invalidations.sql; final version allocation is pending.

-- MR-05 Package A. Apply only after the five corrected-initial MR-04 migrations.
-- Broadcast is an invalidation hint; protected RPCs remain the sole data source.
BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '60s';

DO $preflight$
BEGIN
  IF to_regclass('realtime.messages') IS NULL
     OR to_regprocedure('realtime.send(jsonb,text,text,boolean)') IS NULL
     OR to_regprocedure('realtime.topic()') IS NULL THEN
    RAISE EXCEPTION 'Private Broadcast contract unavailable' USING ERRCODE = 'P0002';
  END IF;
  IF to_regclass('public.interbranch_stock_events') IS NULL
     OR to_regclass('public.staff_notifications') IS NULL
     OR NOT EXISTS(SELECT 1 FROM pg_proc
         WHERE oid='public.swiftpress_notify_configuration_changes(text,jsonb,jsonb)'::regprocedure
           AND proowner='swiftpress_notification_owner'::regrole AND prosecdef
           AND proconfig=ARRAY['search_path=pg_catalog']::text[]
           AND md5(replace(prosrc,E'\r\n',E'\n'))='cd7bc6dcd2b9187a689b5e4eae438433') THEN
    RAISE EXCEPTION 'MR-04 or notification baseline mismatch' USING ERRCODE = '55000';
  END IF;
END $preflight$;

-- A successor may install the approved package only from an absent state.
-- Partial presence is ambiguous applied history and must be reconciled first.
DO $successor_preflight$
BEGIN
  IF EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_mr05_broadcast_owner')
     OR to_regprocedure('public.swiftpress_mr05_can_subscribe(text)') IS NOT NULL
     OR to_regprocedure('public.swiftpress_mr05_emit(text,text,text)') IS NOT NULL
     OR EXISTS(SELECT 1 FROM pg_catalog.pg_policies WHERE schemaname='realtime'
       AND policyname IN ('swiftpress_mr05_private_broadcast_read',
         'swiftpress_mr05_private_broadcast_scope','swiftpress_mr05_no_client_publish'))
     OR EXISTS(SELECT 1 FROM pg_catalog.pg_trigger WHERE NOT tgisinternal
       AND tgname IN ('mr05_inventory_invalidate','mr05_transfer_invalidate',
         'mr05_order_invalidate','mr05_queue_invalidate')) THEN
    RAISE EXCEPTION 'Partial or prior MR-05 Broadcast package detected; reconcile authoritative history'
      USING ERRCODE='55000';
  END IF;
END $successor_preflight$;

CREATE ROLE swiftpress_mr05_broadcast_owner NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE
  NOINHERIT NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA public,realtime TO swiftpress_mr05_broadcast_owner;
GRANT SELECT (id,is_active) ON public.branches TO swiftpress_mr05_broadcast_owner;
CREATE POLICY branches_mr05_broadcast_owner_read ON public.branches
  FOR SELECT TO swiftpress_mr05_broadcast_owner USING (true);
-- Provider-owned send is executable through the supported platform ACL.
-- The application installer cannot manufacture grants on a provider-owned helper.
DO $send_authority$ BEGIN
 IF NOT has_function_privilege('swiftpress_mr05_broadcast_owner',
  'realtime.send(jsonb,text,text,boolean)','EXECUTE') THEN
  RAISE EXCEPTION 'Realtime send execution must be authorized by its platform owner' USING ERRCODE='55000';
 END IF;
END $send_authority$;

-- Preserve pre-existing owner memberships; temporary SET authority has an explicit grantor.
DO $membership_guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.roleid
  WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option
   AND r.rolname IN ('swiftpress_function_owner','swiftpress_notification_owner')) THEN
  RAISE EXCEPTION 'Unexpected inherited owner authority; reconcile catalog' USING ERRCODE='55000'; END IF;
END $membership_guard$;
CREATE TEMP TABLE mr05_base_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_catalog.pg_roles r
 LEFT JOIN pg_catalog.pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_function_owner','swiftpress_notification_owner');
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.is_super_admin(),public.is_branch_admin_for(uuid),
  public.current_user_role(),public.current_branch_id() TO swiftpress_mr05_broadcast_owner;
RESET ROLE;


GRANT CREATE ON SCHEMA public TO swiftpress_mr05_broadcast_owner;
GRANT swiftpress_mr05_broadcast_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;

CREATE FUNCTION public.swiftpress_mr05_can_subscribe(p_topic text) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_branch uuid;
BEGIN
  IF p_topic='swiftpress:configuration' THEN
    IF public.is_super_admin() THEN RETURN true; END IF;
    v_branch:=public.current_branch_id();
    RETURN public.is_branch_admin_for(v_branch) AND EXISTS
      (SELECT 1 FROM public.branches WHERE id=v_branch AND is_active);
  END IF;
  IF p_topic='swiftpress:super' THEN RETURN public.is_super_admin(); END IF;
  IF p_topic !~ '^swiftpress:branch:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
    RETURN false;
  END IF;
  v_branch:=substring(p_topic FROM 19)::uuid;
  RETURN EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active)
    AND (public.is_super_admin() OR public.is_branch_admin_for(v_branch));
END $f$;

CREATE FUNCTION public.swiftpress_mr05_emit(p_topic text,p_feature text,p_event_id text)
RETURNS void LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
  -- A delivery failure must not change the protected business transaction.
  PERFORM realtime.send(jsonb_build_object('feature',p_feature,'event_id',p_event_id),
    'invalidate',p_topic,true);
EXCEPTION WHEN OTHERS THEN
  RAISE WARNING 'MR-05 invalidation unavailable (SQLSTATE %)',SQLSTATE;
END $f$;

CREATE FUNCTION public.swiftpress_mr05_inventory_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_event text:=gen_random_uuid()::text;
BEGIN
  IF TG_OP='UPDATE' AND ROW(OLD.quantity_on_hand,OLD.minimum_threshold)
      IS NOT DISTINCT FROM ROW(NEW.quantity_on_hand,NEW.minimum_threshold) THEN RETURN NEW; END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||NEW.branch_id,'inventory',v_event);
  PERFORM public.swiftpress_mr05_emit('swiftpress:super','inventory',v_event);
  RETURN NEW;
END $f$;

CREATE FUNCTION public.swiftpress_mr05_transfer_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_source uuid;v_destination uuid;
BEGIN
  SELECT source_branch_id,destination_branch_id INTO v_source,v_destination
    FROM public.interbranch_stock_requests WHERE id=NEW.transfer_id;
  IF v_source IS NULL OR v_destination IS NULL THEN RETURN NEW; END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||v_source,'transfer',NEW.operation_id::text);
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||v_destination,'transfer',NEW.operation_id::text);
  PERFORM public.swiftpress_mr05_emit('swiftpress:super','transfer',NEW.operation_id::text);
  RETURN NEW;
END $f$;

CREATE FUNCTION public.swiftpress_mr05_order_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_event text:=gen_random_uuid()::text;
BEGIN
  IF TG_OP='UPDATE' AND ROW(OLD.status,OLD.queue_lane,OLD.branch_id)
      IS NOT DISTINCT FROM ROW(NEW.status,NEW.queue_lane,NEW.branch_id) THEN RETURN NEW; END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||NEW.branch_id,'orders',v_event);
  IF TG_OP='UPDATE' AND OLD.branch_id IS DISTINCT FROM NEW.branch_id THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||OLD.branch_id,'orders',v_event);
  END IF;
  RETURN NEW;
END $f$;

CREATE FUNCTION public.swiftpress_mr05_queue_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_row public.queue_entries%ROWTYPE;v_event text:=gen_random_uuid()::text;
BEGIN
  IF TG_OP='UPDATE' AND ROW(OLD.position,OLD.queue_lane,OLD.removed_at,OLD.branch_id)
      IS NOT DISTINCT FROM ROW(NEW.position,NEW.queue_lane,NEW.removed_at,NEW.branch_id) THEN RETURN NEW; END IF;
  IF TG_OP='DELETE' THEN v_row:=OLD; ELSE v_row:=NEW; END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||v_row.branch_id,'orders',v_event);
  IF TG_OP='UPDATE' AND OLD.branch_id IS DISTINCT FROM NEW.branch_id THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||OLD.branch_id,'orders',v_event);
  END IF;
  RETURN COALESCE(NEW,OLD);
END $f$;

REVOKE ALL ON FUNCTION public.swiftpress_mr05_can_subscribe(text),
  public.swiftpress_mr05_emit(text,text,text),public.swiftpress_mr05_inventory_event(),
  public.swiftpress_mr05_transfer_event(),public.swiftpress_mr05_order_event(),
  public.swiftpress_mr05_queue_event() FROM PUBLIC,anon,authenticated,service_role;
-- Grants are issued by the exact function owner, not the non-inheriting installer.
GRANT EXECUTE ON FUNCTION public.swiftpress_mr05_can_subscribe(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr05_emit(text,text,text) TO swiftpress_notification_owner;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr05_inventory_event(),public.swiftpress_mr05_transfer_event(),
 public.swiftpress_mr05_order_event(),public.swiftpress_mr05_queue_event() TO postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_mr05_broadcast_owner;

-- Realtime authorizes private channel joins using the subscriber's JWT.
CREATE POLICY swiftpress_mr05_private_broadcast_read ON realtime.messages
  FOR SELECT TO authenticated
  USING (realtime.topic() LIKE 'swiftpress:%');
-- Existing permissive Realtime policies combine with OR. A restrictive policy
-- makes the SwiftPress scope check mandatory even when other policies exist.
CREATE POLICY swiftpress_mr05_private_broadcast_scope ON realtime.messages AS RESTRICTIVE
  FOR SELECT TO authenticated
  USING (coalesce(realtime.topic(),'') NOT LIKE 'swiftpress:%'
    OR (extension='broadcast' AND public.swiftpress_mr05_can_subscribe(realtime.topic())));
CREATE POLICY swiftpress_mr05_no_client_publish ON realtime.messages AS RESTRICTIVE
  FOR INSERT TO authenticated
  WITH CHECK (realtime.topic() NOT LIKE 'swiftpress:%');

GRANT SELECT ON public.interbranch_stock_requests TO swiftpress_mr05_broadcast_owner;
CREATE POLICY interbranch_request_mr05_broadcast_read ON public.interbranch_stock_requests
  FOR SELECT TO swiftpress_mr05_broadcast_owner USING (true);

CREATE TRIGGER mr05_inventory_invalidate AFTER INSERT OR UPDATE OF quantity_on_hand,minimum_threshold
  ON public.branch_inventory FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_inventory_event();
CREATE TRIGGER mr05_transfer_invalidate AFTER INSERT ON public.interbranch_stock_events
  FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_transfer_event();
CREATE TRIGGER mr05_order_invalidate AFTER INSERT OR UPDATE OF status,queue_lane,branch_id ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_order_event();
CREATE TRIGGER mr05_queue_invalidate AFTER INSERT OR UPDATE OF position,queue_lane,removed_at,branch_id OR DELETE
  ON public.queue_entries FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_queue_event();

SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_mr05_inventory_event(),public.swiftpress_mr05_transfer_event(),
 public.swiftpress_mr05_order_event(),public.swiftpress_mr05_queue_event() FROM postgres;
RESET ROLE;
REVOKE swiftpress_mr05_broadcast_owner FROM postgres GRANTED BY postgres;

-- Extend only the approved operational configuration observer. Its notification
-- output and no-op/provisional filtering remain unchanged, including zero recipients.
GRANT swiftpress_notification_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_notification_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_notify_configuration_changes(p_area text,p_before jsonb,p_after jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_changes jsonb;v_service text;v_label text;
BEGIN
 SELECT jsonb_agg(jsonb_build_object('field',k,'field_label',coalesce(p_after->k->>'label',p_before->k->>'label'),
 'old_value',p_before->k->'value','new_value',p_after->k->'value','unit',coalesce(p_after->k->'unit',p_before->k->'unit')) ORDER BY k),
 CASE WHEN count(DISTINCT coalesce(p_after->k->>'service',p_before->k->>'service'))=1 THEN min(coalesce(p_after->k->>'service',p_before->k->>'service')) END
 INTO v_changes,v_service FROM (SELECT jsonb_object_keys(p_before||p_after) k) keys
 WHERE p_before->k->'value' IS DISTINCT FROM p_after->k->'value';
 IF v_changes IS NULL THEN RETURN; END IF;
 SELECT display_name INTO v_label FROM public.services WHERE code=v_service;
 PERFORM public.swiftpress_emit_staff_notification(gen_random_uuid(),NULL,'global_configuration_changed',NULL,NULL,
 initcap(replace(p_area,'_',' '))||' changed',jsonb_array_length(v_changes)||' operational values changed.',
 jsonb_build_object('configuration_area',p_area,'configuration_label',initcap(replace(p_area,'_',' ')),'service_code',v_service,'service_label',v_label,'actor_role','super_admin','changes',v_changes));
 PERFORM public.swiftpress_mr05_emit('swiftpress:configuration','configuration',gen_random_uuid()::text);
END;$f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_notification_owner;


DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.mr05_base_memberships LOOP
  IF r.set_option IS NULL THEN
   EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN
   EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname);
  END IF;
 END LOOP;
END $restore$;
COMMIT;
