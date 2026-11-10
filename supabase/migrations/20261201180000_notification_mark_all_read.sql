-- Approved scope: Mark All as Read for existing Registered Customer and staff inboxes.
-- Only the authenticated recipient's unread rows are updated. No deletes,
-- new notification storage, delivery, or changes to existing read functions.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
DO $guard$
BEGIN
 IF current_user <> 'postgres'
   OR NOT EXISTS (
     SELECT 1 FROM pg_proc p
     WHERE p.oid='public.mark_my_notification_read(uuid)'::regprocedure
       AND p.proowner='swiftpress_notification_owner'::regrole AND p.prosecdef
       AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
   )
   OR NOT EXISTS (
     SELECT 1 FROM pg_proc p
     WHERE p.oid='public.mark_my_staff_notification_read(uuid)'::regprocedure
       AND p.proowner='swiftpress_notification_owner'::regrole AND p.prosecdef
       AND p.proconfig=ARRAY['search_path=pg_catalog']::text[]
   )
 THEN RAISE EXCEPTION 'Notification read contract differs; Architecture review required' USING ERRCODE='55000';
 END IF;
END $guard$;

GRANT swiftpress_notification_owner TO postgres
  WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_notification_owner;

CREATE FUNCTION public.mark_all_my_notifications_read() RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_profile uuid:=public.current_profile_id();
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' OR v_profile IS NULL
 THEN RAISE EXCEPTION 'Active Registered Customer required' USING ERRCODE='42501'; END IF;
 UPDATE public.notifications SET read_at=clock_timestamp()
 WHERE customer_id=v_profile AND read_at IS NULL;
 RETURN true;
END;$f$;

CREATE FUNCTION public.mark_all_my_staff_notifications_read() RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_profile uuid:=public.current_profile_id();v_role public.user_role:=public.current_user_role();v_branch uuid;
BEGIN
 IF v_profile IS NULL OR v_role IS NULL OR v_role NOT IN ('branch_admin','super_admin')
 THEN RAISE EXCEPTION 'Active staff required' USING ERRCODE='42501'; END IF;
 IF v_role='branch_admin' THEN
  v_branch:=public.current_branch_id();
  IF v_branch IS NULL OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active)
  THEN RAISE EXCEPTION 'Active assigned branch required' USING ERRCODE='42501'; END IF;
 END IF;
 UPDATE public.staff_notifications SET read_at=clock_timestamp()
 WHERE recipient_profile_id=v_profile AND read_at IS NULL
   AND (v_role='super_admin' OR branch_id=v_branch);
 RETURN true;
END;$f$;

REVOKE ALL ON FUNCTION public.mark_all_my_notifications_read(),
 public.mark_all_my_staff_notifications_read() FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.mark_all_my_notifications_read(),
 public.mark_all_my_staff_notifications_read() TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_notification_owner;
REVOKE swiftpress_notification_owner FROM postgres GRANTED BY postgres;
COMMIT;
