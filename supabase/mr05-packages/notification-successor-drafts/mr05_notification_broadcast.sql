-- UNVERSIONED / NON-EXECUTABLE DRAFT — MR05-NOTIFICATION-BROADCAST-V1.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='60s';
DO $preflight$
BEGIN
 IF to_regprocedure('public.swiftpress_mr05_emit(text,text,text)') IS NULL
  OR to_regprocedure('public.swiftpress_mr05_can_subscribe(text)') IS NULL
  OR to_regclass('public.notifications') IS NULL OR to_regclass('public.staff_notifications') IS NULL
 THEN RAISE EXCEPTION 'MR-05 notification Broadcast prerequisites unavailable' USING ERRCODE='55000'; END IF;
END $preflight$;

GRANT SELECT(id,customer_id,read_at) ON public.notifications TO swiftpress_mr05_broadcast_owner;
GRANT SELECT(id,recipient_profile_id,read_at) ON public.staff_notifications TO swiftpress_mr05_broadcast_owner;
CREATE POLICY notifications_mr05_broadcast_read ON public.notifications
 FOR SELECT TO swiftpress_mr05_broadcast_owner USING(true);
CREATE POLICY staff_notifications_mr05_broadcast_read ON public.staff_notifications
 FOR SELECT TO swiftpress_mr05_broadcast_owner USING(true);

GRANT CREATE ON SCHEMA public TO swiftpress_mr05_broadcast_owner;
GRANT swiftpress_mr05_broadcast_owner TO postgres WITH INHERIT FALSE, SET TRUE;
SET LOCAL ROLE swiftpress_mr05_broadcast_owner;
CREATE OR REPLACE FUNCTION public.swiftpress_mr05_can_subscribe(p_topic text) RETURNS boolean
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_branch uuid;v_recipient uuid;v_profile uuid:=public.current_profile_id();v_role public.user_role:=public.current_user_role();
BEGIN
 IF p_topic~'^swiftpress:notification:customer:[0-9a-f-]{36}$' THEN
  v_recipient:=substring(p_topic FROM 34)::uuid;
  RETURN v_role='customer' AND v_profile=v_recipient;
 END IF;
 IF p_topic~'^swiftpress:notification:staff:[0-9a-f-]{36}$' THEN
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

CREATE FUNCTION public.swiftpress_mr05_notification_event() RETURNS trigger
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_recipient uuid;v_row_id uuid;v_event uuid:=gen_random_uuid();
BEGIN
 IF TG_OP='UPDATE' AND OLD.read_at IS NOT DISTINCT FROM NEW.read_at THEN RETURN NEW; END IF;
 IF TG_TABLE_NAME='notifications' THEN v_recipient:=NEW.customer_id; ELSE v_recipient:=NEW.recipient_profile_id; END IF;
 v_row_id:=NEW.id;
 PERFORM public.swiftpress_mr05_emit('swiftpress:notification:'||CASE WHEN TG_TABLE_NAME='notifications' THEN 'customer:' ELSE 'staff:' END||v_recipient,
  'notifications',v_event::text);
 RETURN NEW;
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_mr05_notification_event() FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_mr05_broadcast_owner;
REVOKE swiftpress_mr05_broadcast_owner FROM postgres;

CREATE TRIGGER mr05_customer_notification_invalidate AFTER INSERT OR UPDATE OF read_at ON public.notifications
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_notification_event();
CREATE TRIGGER mr05_staff_notification_invalidate AFTER INSERT OR UPDATE OF read_at ON public.staff_notifications
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr05_notification_event();
COMMIT;
