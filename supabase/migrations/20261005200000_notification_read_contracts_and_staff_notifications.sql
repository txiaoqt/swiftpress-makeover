BEGIN;
ALTER TYPE public.notification_type ADD VALUE IF NOT EXISTS 'processing';
CREATE TABLE public.staff_notifications (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(), event_id uuid NOT NULL,
 recipient_profile_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE RESTRICT,
 branch_id uuid NOT NULL REFERENCES public.branches(id) ON DELETE RESTRICT,
 event_type text NOT NULL CHECK(event_type IN ('tarpaulin_approved','tarpaulin_changes_requested','inventory_low_stock','inventory_out_of_stock','global_configuration_changed')),
 order_id uuid REFERENCES public.orders(id) ON DELETE RESTRICT,
 inventory_item_id uuid REFERENCES public.inventory_items(id) ON DELETE RESTRICT,
 title text NOT NULL,body text NOT NULL,
 data jsonb NOT NULL DEFAULT '{}'::jsonb CHECK(jsonb_typeof(data)='object'),
 read_at timestamptz,created_at timestamptz NOT NULL DEFAULT now(),UNIQUE(event_id,recipient_profile_id)
);
CREATE INDEX staff_notifications_recipient_newest_idx ON public.staff_notifications(recipient_profile_id,created_at DESC,id DESC);
CREATE INDEX staff_notifications_unread_recipient_idx ON public.staff_notifications(recipient_profile_id) WHERE read_at IS NULL;
CREATE INDEX notifications_customer_newest_idx ON public.notifications(customer_id,created_at DESC,id DESC);
ALTER TABLE public.staff_notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.staff_notifications FROM PUBLIC,anon,authenticated,service_role;
CREATE ROLE swiftpress_notification_owner NOLOGIN NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT NOREPLICATION NOBYPASSRLS;
GRANT USAGE ON SCHEMA public TO swiftpress_notification_owner;
GRANT SELECT,INSERT ON public.staff_notifications,public.notifications TO swiftpress_notification_owner;
GRANT UPDATE(read_at) ON public.staff_notifications,public.notifications TO swiftpress_notification_owner;
GRANT SELECT ON public.profiles,public.branches,public.orders,public.order_files,public.inventory_items TO swiftpress_notification_owner;
GRANT swiftpress_function_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
GRANT EXECUTE ON FUNCTION public.current_profile_id(),public.current_user_role(),public.current_branch_id() TO swiftpress_notification_owner;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
CREATE POLICY staff_notifications_internal ON public.staff_notifications TO swiftpress_notification_owner USING(true) WITH CHECK(true);
CREATE POLICY notifications_notification_read ON public.notifications FOR SELECT TO swiftpress_notification_owner USING(true);
CREATE POLICY notifications_notification_insert ON public.notifications FOR INSERT TO swiftpress_notification_owner WITH CHECK(true);
CREATE POLICY notifications_notification_mark ON public.notifications FOR UPDATE TO swiftpress_notification_owner USING(true) WITH CHECK(true);
CREATE POLICY profiles_notification_read ON public.profiles FOR SELECT TO swiftpress_notification_owner USING(true);
CREATE POLICY branches_notification_read ON public.branches FOR SELECT TO swiftpress_notification_owner USING(true);
CREATE POLICY orders_notification_read ON public.orders FOR SELECT TO swiftpress_notification_owner USING(true);
CREATE POLICY order_files_notification_read ON public.order_files FOR SELECT TO swiftpress_notification_owner USING(true);
CREATE POLICY inventory_items_notification_read ON public.inventory_items FOR SELECT TO swiftpress_notification_owner USING(true);
GRANT swiftpress_notification_owner TO postgres
  WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_notification_owner;
SET LOCAL ROLE swiftpress_notification_owner;
CREATE FUNCTION public.get_my_notifications(p_limit integer DEFAULT 20) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_profile uuid:=public.current_profile_id();v_rows jsonb;
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' OR v_profile IS NULL THEN RAISE EXCEPTION 'Active Registered Customer required' USING ERRCODE='42501'; END IF;
 IF p_limit IS NULL OR p_limit<1 OR p_limit>50 THEN RAISE EXCEPTION 'Notification limit must be 1 to 50' USING ERRCODE='22023'; END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.created_at DESC,r.id DESC),'[]'::jsonb) INTO v_rows FROM (
 SELECT id,order_id,type,title,body,data,read_at,created_at FROM public.notifications WHERE customer_id=v_profile ORDER BY created_at DESC,id DESC LIMIT p_limit) r;
 RETURN jsonb_build_object('notifications',v_rows,'unread_count',(SELECT count(*) FROM public.notifications WHERE customer_id=v_profile AND read_at IS NULL));
END;$f$;
CREATE FUNCTION public.mark_my_notification_read(p_notification_id uuid) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_profile uuid:=public.current_profile_id();
BEGIN
 IF public.current_user_role() IS DISTINCT FROM 'customer' OR v_profile IS NULL THEN RAISE EXCEPTION 'Active Registered Customer required' USING ERRCODE='42501'; END IF;
 UPDATE public.notifications SET read_at=coalesce(read_at,clock_timestamp()) WHERE id=p_notification_id AND customer_id=v_profile;
 IF NOT FOUND THEN RAISE EXCEPTION 'Notification unavailable' USING ERRCODE='42501'; END IF;
 RETURN true;
END;$f$;
CREATE FUNCTION public.get_my_staff_notifications(p_limit integer DEFAULT 20) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_profile uuid:=public.current_profile_id();v_role public.user_role:=public.current_user_role();v_branch uuid;v_rows jsonb;
BEGIN
 IF v_profile IS NULL OR v_role IS NULL OR v_role NOT IN ('branch_admin','super_admin') THEN RAISE EXCEPTION 'Active staff required' USING ERRCODE='42501'; END IF;
 IF v_role='branch_admin' THEN
 v_branch:=public.current_branch_id();
 IF v_branch IS NULL OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active) THEN RAISE EXCEPTION 'Active assigned branch required' USING ERRCODE='42501'; END IF;
 END IF;
 IF p_limit IS NULL OR p_limit<1 OR p_limit>50 THEN RAISE EXCEPTION 'Notification limit must be 1 to 50' USING ERRCODE='22023'; END IF;
 SELECT coalesce(jsonb_agg(to_jsonb(r) ORDER BY r.created_at DESC,r.id DESC),'[]'::jsonb) INTO v_rows FROM (
 SELECT id,event_id,branch_id,event_type,order_id,inventory_item_id,title,body,data,read_at,created_at FROM public.staff_notifications
 WHERE recipient_profile_id=v_profile AND (v_role='super_admin' OR branch_id=v_branch) ORDER BY created_at DESC,id DESC LIMIT p_limit) r;
 RETURN jsonb_build_object('notifications',v_rows,'unread_count',(SELECT count(*) FROM public.staff_notifications WHERE recipient_profile_id=v_profile AND (v_role='super_admin' OR branch_id=v_branch) AND read_at IS NULL));
END;$f$;
CREATE FUNCTION public.mark_my_staff_notification_read(p_notification_id uuid) RETURNS boolean
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_profile uuid:=public.current_profile_id();v_role public.user_role:=public.current_user_role();v_branch uuid;
BEGIN
 IF v_profile IS NULL OR v_role IS NULL OR v_role NOT IN ('branch_admin','super_admin') THEN RAISE EXCEPTION 'Active staff required' USING ERRCODE='42501'; END IF;
 IF v_role='branch_admin' THEN
 v_branch:=public.current_branch_id();
 IF v_branch IS NULL OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=v_branch AND is_active) THEN RAISE EXCEPTION 'Active assigned branch required' USING ERRCODE='42501'; END IF;
 END IF;
 UPDATE public.staff_notifications SET read_at=coalesce(read_at,clock_timestamp()) WHERE id=p_notification_id AND recipient_profile_id=v_profile AND (v_role='super_admin' OR branch_id=v_branch);
 IF NOT FOUND THEN RAISE EXCEPTION 'Notification unavailable' USING ERRCODE='42501'; END IF;
 RETURN true;
END;$f$;
CREATE FUNCTION public.swiftpress_emit_staff_notification(p_event uuid,p_branch uuid,p_type text,p_order uuid,p_item uuid,p_title text,p_body text,p_data jsonb) RETURNS void
LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 INSERT INTO public.staff_notifications(event_id,recipient_profile_id,branch_id,event_type,order_id,inventory_item_id,title,body,data)
 SELECT p_event,p.id,CASE WHEN p_type='global_configuration_changed' THEN p.branch_id ELSE p_branch END,p_type,p_order,p_item,p_title,p_body,p_data
 FROM public.profiles p WHERE p.is_active AND (
 (p.role='branch_admin' AND EXISTS(SELECT 1 FROM public.branches b WHERE b.id=p.branch_id AND b.is_active) AND (p_type='global_configuration_changed' OR p.branch_id=p_branch))
 OR (p.role='super_admin' AND p_type IN ('inventory_low_stock','inventory_out_of_stock') AND EXISTS(SELECT 1 FROM public.branches b WHERE b.id=p_branch AND b.is_active)));
END;$f$;
REVOKE ALL ON FUNCTION public.get_my_notifications(integer),public.mark_my_notification_read(uuid),public.get_my_staff_notifications(integer),public.mark_my_staff_notification_read(uuid),public.swiftpress_emit_staff_notification(uuid,uuid,text,uuid,uuid,text,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_my_notifications(integer),public.mark_my_notification_read(uuid),public.get_my_staff_notifications(integer),public.mark_my_staff_notification_read(uuid) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_notification_owner;
REVOKE swiftpress_notification_owner FROM postgres GRANTED BY postgres;
COMMIT;
