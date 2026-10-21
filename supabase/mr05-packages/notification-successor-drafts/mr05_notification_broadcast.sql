-- UNVERSIONED / NON-EXECUTABLE DRAFT â€” MR05-NOTIFICATION-BROADCAST-V1.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
DO $preflight$
BEGIN
 IF to_regprocedure('public.swiftpress_mr05_emit(text,text,text)') IS NULL
  OR to_regprocedure('public.swiftpress_mr05_can_subscribe(text)') IS NULL
  OR to_regclass('public.notifications') IS NULL OR to_regclass('public.staff_notifications') IS NULL
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.swiftpress_mr05_can_subscribe(text)'::regprocedure
    AND proowner='swiftpress_mr05_broadcast_owner'::regrole AND prosecdef
    AND proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND md5(replace(prosrc,E'\r\n',E'\n'))='1cdf8a5bb276ad7c412275a0e79942af')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.swiftpress_mr05_emit(text,text,text)'::regprocedure
    AND proowner='swiftpress_mr05_broadcast_owner'::regrole AND prosecdef
    AND proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND md5(replace(prosrc,E'\r\n',E'\n'))='995b467da0f824749df7bfd1dec2207e')
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.current_profile_id()'::regprocedure
    AND proowner='swiftpress_function_owner'::regrole AND prosecdef
    AND proconfig=ARRAY['search_path=pg_catalog']::text[])
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_policy
   WHERE polrelid='realtime.messages'::regclass AND polname='swiftpress_mr05_emitter_insert'
    AND polcmd='a' AND polpermissive
    AND polroles=ARRAY['swiftpress_mr05_broadcast_owner'::regrole::oid])
  OR to_regprocedure('public.swiftpress_mr05_notification_event()') IS NOT NULL
 THEN RAISE EXCEPTION 'MR-05 notification Broadcast prerequisites unavailable' USING ERRCODE='55000'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.swiftpress_mr05_order_event()'::regprocedure
    AND proowner='swiftpress_mr05_broadcast_owner'::regrole AND prosecdef
    AND proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND md5(replace(prosrc,E'\r\n',E'\n'))='d4e545a178475d3dfce63fdda77e906d') THEN
  RAISE EXCEPTION 'MR-05 tracking producer prerequisite mismatch' USING ERRCODE='55000'; END IF;
 IF NOT EXISTS(SELECT 1 FROM pg_catalog.pg_proc
   WHERE oid='public.swiftpress_mr05_queue_event()'::regprocedure
    AND proowner='swiftpress_mr05_broadcast_owner'::regrole AND prosecdef
    AND proconfig=ARRAY['search_path=pg_catalog']::text[]
    AND md5(replace(prosrc,E'\r\n',E'\n'))='f62cdffd46f88a884efda95585b8d17c') THEN
  RAISE EXCEPTION 'MR-05 tracking producer prerequisite mismatch' USING ERRCODE='55000'; END IF;
END $preflight$;

ALTER POLICY swiftpress_mr05_emitter_insert ON realtime.messages
  TO swiftpress_mr05_broadcast_owner
  WITH CHECK (
    private IS TRUE
    AND extension = 'broadcast'
    AND event = 'invalidate'
    AND jsonb_typeof(payload) = 'object'
    AND payload ?& ARRAY['id', 'feature', 'event_id']
    AND payload - 'id' - 'feature' - 'event_id' = '{}'::jsonb
    AND (payload->>'id') = id::text
    AND (payload->>'event_id') ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
    AND (
      (topic ~ '^swiftpress:branch:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        AND payload->>'feature' IN ('inventory', 'transfer', 'orders'))
      OR (topic = 'swiftpress:super'
        AND payload->>'feature' IN ('inventory', 'transfer', 'orders'))
      OR (topic ~ '^swiftpress:notification:(customer|staff):[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        AND payload->>'feature' = 'notifications')
      OR (topic = 'swiftpress:configuration'
        AND payload->>'feature' = 'configuration')
    )
  );

-- Grant through the exact helper owner, preserving existing ADMIN-only memberships.
DO $membership_guard$
BEGIN
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_auth_members m JOIN pg_catalog.pg_roles r ON r.oid=m.roleid
  WHERE m.member='postgres'::regrole AND m.grantor='postgres'::regrole AND m.inherit_option
   AND r.rolname IN ('swiftpress_function_owner','swiftpress_mr05_broadcast_owner')) THEN
  RAISE EXCEPTION 'Unexpected inherited owner authority; reconcile catalog' USING ERRCODE='55000'; END IF;
END $membership_guard$;
CREATE TEMP TABLE mr05_notification_memberships ON COMMIT DROP AS
 SELECT r.rolname,m.set_option FROM pg_catalog.pg_roles r
 LEFT JOIN pg_catalog.pg_auth_members m ON m.roleid=r.oid
  AND m.member='postgres'::regrole AND m.grantor='postgres'::regrole
 WHERE r.rolname IN ('swiftpress_function_owner','swiftpress_mr05_broadcast_owner');
GRANT swiftpress_function_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_profile_id() TO swiftpress_mr05_broadcast_owner;
RESET ROLE;

-- Queue tracking reads only the registered owner of an affected order.
GRANT SELECT(id,customer_id) ON public.orders TO swiftpress_mr05_broadcast_owner;
CREATE POLICY orders_mr05_tracking_read ON public.orders
 FOR SELECT TO swiftpress_mr05_broadcast_owner USING(true);
GRANT SELECT(id,customer_id,read_at) ON public.notifications TO swiftpress_mr05_broadcast_owner;
GRANT SELECT(id,recipient_profile_id,read_at) ON public.staff_notifications TO swiftpress_mr05_broadcast_owner;
CREATE POLICY notifications_mr05_broadcast_read ON public.notifications
 FOR SELECT TO swiftpress_mr05_broadcast_owner USING(true);
CREATE POLICY staff_notifications_mr05_broadcast_read ON public.staff_notifications
 FOR SELECT TO swiftpress_mr05_broadcast_owner USING(true);

GRANT CREATE ON SCHEMA public TO swiftpress_mr05_broadcast_owner;
GRANT swiftpress_mr05_broadcast_owner TO postgres WITH INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_mr05_can_subscribe(p_topic text) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_branch uuid;v_recipient uuid;v_profile uuid:=public.current_profile_id();v_role public.user_role:=public.current_user_role();
BEGIN
 IF v_profile IS NULL OR v_role IS NULL THEN RETURN false; END IF;
 IF p_topic~'^swiftpress:notification:customer:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
  v_recipient:=substring(p_topic FROM 34)::uuid;
  RETURN v_role='customer' AND v_profile=v_recipient;
 END IF;
 IF p_topic~'^swiftpress:notification:staff:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN
  v_recipient:=substring(p_topic FROM 31)::uuid;
  RETURN v_role IN ('branch_admin','super_admin') AND v_profile=v_recipient
   AND (v_role='super_admin' OR (public.current_branch_id() IS NOT NULL
    AND public.is_branch_admin_for(public.current_branch_id())
    AND EXISTS(SELECT 1 FROM public.branches WHERE id=public.current_branch_id() AND is_active)));
 END IF;
 IF p_topic='swiftpress:configuration' THEN
  IF public.is_super_admin() THEN RETURN true; END IF;
  v_branch:=public.current_branch_id();
  RETURN public.is_branch_admin_for(v_branch) AND EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active);
 END IF;
 IF p_topic='swiftpress:super' THEN RETURN public.is_super_admin(); END IF;
 IF p_topic!~'^swiftpress:branch:[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$' THEN RETURN false; END IF;
 v_branch:=substring(p_topic FROM 19)::uuid;
 RETURN EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active)
  AND (public.is_super_admin() OR public.is_branch_admin_for(v_branch));
EXCEPTION WHEN invalid_text_representation THEN RETURN false;
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_mr05_order_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_event text:=gen_random_uuid()::text;
BEGIN
  IF TG_OP='UPDATE' AND ROW(OLD.status,OLD.queue_lane,OLD.branch_id)
      IS NOT DISTINCT FROM ROW(NEW.status,NEW.queue_lane,NEW.branch_id) THEN RETURN NEW; END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||NEW.branch_id,'orders',v_event);
  IF TG_OP='UPDATE' AND OLD.branch_id IS DISTINCT FROM NEW.branch_id THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||OLD.branch_id,'orders',v_event);
  END IF;
  IF NEW.customer_id IS NOT NULL THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:notification:customer:'||NEW.customer_id,'notifications',v_event);
  END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:super','orders',v_event);
  RETURN NEW;
END $f$;

CREATE OR REPLACE FUNCTION public.swiftpress_mr05_queue_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_customer uuid;v_row public.queue_entries%ROWTYPE;v_event text:=gen_random_uuid()::text;
BEGIN
  IF TG_OP='UPDATE' AND ROW(OLD.position,OLD.queue_lane,OLD.removed_at,OLD.branch_id)
      IS NOT DISTINCT FROM ROW(NEW.position,NEW.queue_lane,NEW.removed_at,NEW.branch_id) THEN RETURN NEW; END IF;
  IF TG_OP='DELETE' THEN v_row:=OLD; ELSE v_row:=NEW; END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||v_row.branch_id,'orders',v_event);
  IF TG_OP='UPDATE' AND OLD.branch_id IS DISTINCT FROM NEW.branch_id THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:branch:'||OLD.branch_id,'orders',v_event);
  END IF;
  SELECT customer_id INTO v_customer FROM public.orders WHERE id=v_row.order_id;
  IF v_customer IS NOT NULL THEN
    PERFORM public.swiftpress_mr05_emit('swiftpress:notification:customer:'||v_customer,'notifications',v_event);
  END IF;
  PERFORM public.swiftpress_mr05_emit('swiftpress:super','orders',v_event);
  RETURN COALESCE(NEW,OLD);
END $f$;

CREATE FUNCTION public.swiftpress_mr05_notification_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_recipient uuid;v_event uuid:=gen_random_uuid();
BEGIN
 IF TG_OP='UPDATE' AND OLD.read_at IS NOT DISTINCT FROM NEW.read_at THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='notifications' THEN v_recipient:=NEW.customer_id; ELSE v_recipient:=NEW.recipient_profile_id; END IF;
 PERFORM public.swiftpress_mr05_emit('swiftpress:notification:'||CASE WHEN TG_TABLE_NAME='notifications' THEN 'customer:' ELSE 'staff:' END||v_recipient,
  'notifications',v_event::text);
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr05_notification_event() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr05_notification_event() TO postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_mr05_broadcast_owner;


CREATE TRIGGER mr05_customer_notification_invalidate AFTER INSERT OR UPDATE OF read_at ON public.notifications
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_notification_event();
CREATE TRIGGER mr05_staff_notification_invalidate AFTER INSERT OR UPDATE OF read_at ON public.staff_notifications
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_notification_event();
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_mr05_notification_event() FROM postgres;
RESET ROLE;
DO $restore$
DECLARE r record;
BEGIN
 FOR r IN SELECT * FROM pg_temp.mr05_notification_memberships LOOP
  IF r.set_option IS NULL THEN
   EXECUTE format('REVOKE %I FROM postgres GRANTED BY postgres',r.rolname);
  ELSIF NOT r.set_option THEN
   EXECUTE format('GRANT %I TO postgres WITH SET FALSE GRANTED BY postgres',r.rolname);
  END IF;
 END LOOP;
END $restore$;
COMMIT;
