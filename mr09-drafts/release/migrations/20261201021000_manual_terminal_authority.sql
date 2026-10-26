-- PROVISIONAL, UNAPPLIED. After all eleven pinned CP migrations, the unchanged
-- 010000 foundation and the 020000 continuity draft. No lifecycle activation.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_terminal_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members;
CREATE TEMP TABLE mr09_terminal_schema ON COMMIT DROP AS
 SELECT nspacl FROM pg_catalog.pg_namespace WHERE nspname='public';
DO $guard$ BEGIN
 IF current_user<>'postgres' OR to_regprocedure('public.create_manual_order_submission(text,uuid)') IS NULL
  OR to_regprocedure('swiftpress_abandoned_drafts.cancel_upload(uuid)') IS NULL
  OR to_regnamespace('swiftpress_manual') IS NOT NULL
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM mr09_terminal_members WHERE roleid='swiftpress_function_owner'::regrole
   AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION 'Manual terminal predecessor or installation authority differs' USING ERRCODE='55000';
 END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
CREATE SCHEMA swiftpress_manual AUTHORIZATION swiftpress_function_owner;
REVOKE ALL ON SCHEMA swiftpress_manual FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.current_profile_id(),public.current_branch_id(),
 public.current_user_role(),public.is_branch_admin_for(uuid) TO swiftpress_function_owner;
GRANT SELECT(id,is_active) ON public.branches TO swiftpress_function_owner;
GRANT SELECT(origin,branch_locked_at,initiating_branch_admin_id,creation_request_id)
 ON public.order_submissions TO swiftpress_function_owner;
CREATE POLICY mr09_owner_submission_select ON public.order_submissions FOR SELECT TO swiftpress_function_owner
 USING(origin='staff_initiated' AND (public.is_branch_admin_for(branch_id) IS TRUE OR public.swiftpress_is_service_role_request()));
CREATE POLICY mr09_owner_submission_terminal ON public.order_submissions FOR UPDATE TO swiftpress_function_owner
 USING(origin='staff_initiated' AND public.is_branch_admin_for(branch_id) IS TRUE)
 WITH CHECK(origin='staff_initiated' AND public.is_branch_admin_for(branch_id) IS TRUE);
CREATE POLICY mr09_owner_order_select ON public.orders FOR SELECT TO swiftpress_function_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=orders.submission_id
  AND s.origin='staff_initiated' AND (public.is_branch_admin_for(s.branch_id) IS TRUE OR public.swiftpress_is_service_role_request())));
CREATE POLICY mr09_owner_payment_select ON public.payments FOR SELECT TO swiftpress_function_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=payments.submission_id
  AND s.origin='staff_initiated' AND (public.is_branch_admin_for(s.branch_id) IS TRUE OR public.swiftpress_is_service_role_request())));
CREATE POLICY mr09_owner_file_select ON public.order_files FOR SELECT TO swiftpress_function_owner
 USING(EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=order_files.submission_id
  AND s.origin='staff_initiated' AND (public.is_branch_admin_for(s.branch_id) IS TRUE OR public.swiftpress_is_service_role_request())));
SET LOCAL ROLE swiftpress_function_owner;
ALTER DEFAULT PRIVILEGES IN SCHEMA swiftpress_manual REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;
ALTER DEFAULT PRIVILEGES IN SCHEMA swiftpress_manual REVOKE ALL ON TABLES FROM PUBLIC;
CREATE TABLE swiftpress_manual.terminals(
 submission_id uuid PRIMARY KEY REFERENCES public.order_submissions(id),
 branch_id uuid NOT NULL,
 request_id uuid NOT NULL,
 actor_id uuid NOT NULL,
 reason text NOT NULL CHECK(reason='abandoned'),
 closed_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 UNIQUE(branch_id,request_id)
);
ALTER TABLE swiftpress_manual.terminals ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_manual.terminals FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_manual.terminals TO swiftpress_function_owner USING(true) WITH CHECK(true);
CREATE FUNCTION swiftpress_manual.staff_scope(p_submission_id uuid) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE b uuid:=public.current_branch_id();
BEGIN
 IF public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'branch_admin'
  OR b IS NULL OR public.is_branch_admin_for(b) IS NOT TRUE
  OR NOT EXISTS(SELECT 1 FROM public.branches WHERE id=b AND is_active IS TRUE)
  OR NOT EXISTS(SELECT 1 FROM public.order_submissions WHERE id=p_submission_id AND branch_id=b
   AND origin='staff_initiated' AND order_type='walk_in' AND customer_id IS NULL
   AND guest_session_id IS NULL AND branch_locked_at IS NOT NULL) THEN
  RAISE EXCEPTION 'Active assigned Manual Branch Admin authority required' USING ERRCODE='42501';
 END IF;
 RETURN b;
END $f$;
CREATE FUNCTION public.swiftpress_manual_actor_for(p_submission_id uuid,p_branch_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(public.current_user_role()='branch_admin' AND public.current_profile_id() IS NOT NULL
  AND public.is_branch_admin_for(p_branch_id) IS TRUE AND EXISTS(
   SELECT 1 FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id
   WHERE s.id=p_submission_id AND s.branch_id=p_branch_id AND b.is_active IS TRUE
    AND s.origin='staff_initiated' AND s.order_type='walk_in' AND s.customer_id IS NULL
    AND s.guest_session_id IS NULL AND s.branch_locked_at IS NOT NULL
    AND NOT EXISTS(SELECT 1 FROM swiftpress_manual.terminals t WHERE t.submission_id=s.id)),false)
$f$;
CREATE FUNCTION swiftpress_manual.immutable_terminal() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN RAISE EXCEPTION 'Manual terminal evidence is permanent' USING ERRCODE='55000'; END $f$;
CREATE TRIGGER immutable_terminal BEFORE UPDATE OR DELETE ON swiftpress_manual.terminals
 FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.immutable_terminal();
CREATE FUNCTION public.swiftpress_mr09_guard_terminal_submission() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF OLD.origin='staff_initiated' AND EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=OLD.id) THEN
  IF TG_OP='DELETE' OR OLD.status='expired' OR NEW.status<>'expired'
   OR (to_jsonb(NEW)-'status'-'updated_at') IS DISTINCT FROM (to_jsonb(OLD)-'status'-'updated_at') THEN
   RAISE EXCEPTION 'Manual terminal submission cannot be resumed or changed' USING ERRCODE='55000'; END IF;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $f$;
CREATE FUNCTION public.close_unpaid_manual_submission(p_submission_id uuid,p_request_id uuid)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='3s' AS $f$
DECLARE b uuid; s record; t swiftpress_manual.terminals%ROWTYPE; w record;
BEGIN
 b:=swiftpress_manual.staff_scope(p_submission_id);
 IF p_request_id IS NULL THEN
  RAISE EXCEPTION 'Explicit abandonment request required' USING ERRCODE='22023'; END IF;
 SELECT status,configuration_locked_at INTO s FROM public.order_submissions WHERE id=p_submission_id FOR UPDATE;
 SELECT * INTO t FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id;
 IF FOUND THEN
  IF t.request_id IS DISTINCT FROM p_request_id THEN
   RAISE EXCEPTION 'Terminal request meaning is immutable' USING ERRCODE='PT409'; END IF;
  RETURN jsonb_build_object('submission_id',p_submission_id,'status','expired','reason',t.reason,'closed_at',t.closed_at);
 END IF;
 -- Locked quotations retain every financial/production field; only status changes.
 -- Any payment attempt or final order excludes this unpaid Leave transition.
 IF s.status NOT IN ('draft','payment_pending')
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id) THEN
  RAISE EXCEPTION 'Manual submission is not eligible for unpaid terminal closure' USING ERRCODE='55000'; END IF;
 INSERT INTO swiftpress_manual.terminals(submission_id,branch_id,request_id,actor_id,reason)
 VALUES(p_submission_id,b,p_request_id,public.current_profile_id(),'abandoned') RETURNING * INTO t;
 UPDATE public.order_submissions SET status='expired' WHERE id=p_submission_id;
 -- Close adoption, never assert physical finality for a started/uncertain writer.
 FOR w IN SELECT attempt_id FROM swiftpress_abandoned_drafts.writes
  WHERE submission_id=p_submission_id AND managed AND logical_file_id IS NULL ORDER BY attempt_id LOOP
  PERFORM swiftpress_abandoned_drafts.cancel_upload(w.attempt_id);
 END LOOP;
 RETURN jsonb_build_object('submission_id',p_submission_id,'status','expired','reason',t.reason,'closed_at',t.closed_at);
END $f$;
REVOKE ALL ON FUNCTION public.swiftpress_manual_actor_for(uuid,uuid),public.swiftpress_mr09_guard_terminal_submission(),
 public.close_unpaid_manual_submission(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.swiftpress_manual_actor_for(uuid,uuid) TO swiftpress_registered_order_owner,swiftpress_customer_configuration_owner,swiftpress_file_analysis_owner,
 swiftpress_file_validation_owner,swiftpress_bw_cost_owner,swiftpress_colored_cost_owner,swiftpress_book_binding_cost_owner,swiftpress_photo_cost_owner;
GRANT EXECUTE ON FUNCTION public.close_unpaid_manual_submission(uuid,uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.swiftpress_mr09_guard_terminal_submission() TO postgres;
RESET ROLE;
CREATE TRIGGER mr09_terminal_submission BEFORE UPDATE OR DELETE ON public.order_submissions
 FOR EACH ROW EXECUTE FUNCTION public.swiftpress_mr09_guard_terminal_submission();
SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.swiftpress_mr09_guard_terminal_submission() FROM postgres;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
REVOKE ALL ON TABLE swiftpress_manual.terminals FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_manual FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
-- CP claim/start runs as this FORCE-RLS owner through authenticator, not as
-- session_user postgres. Existing column UPDATE grants permit row locking;
-- this policy adds only eligible Manual rows, never permission to store one.
CREATE POLICY mr09_owner_manual_writer_lock ON public.order_submissions
 FOR UPDATE TO swiftpress_function_owner
 USING(public.swiftpress_is_service_role_request() IS TRUE
  AND origin='staff_initiated' AND order_type='walk_in'
  AND customer_id IS NULL AND guest_session_id IS NULL
  AND status='draft' AND branch_locked_at IS NOT NULL AND configuration_locked_at IS NULL
  AND service_code IN ('bw_print','colored_print','book_binding','photo_print')
  AND EXISTS(SELECT 1 FROM public.branches b WHERE b.id=order_submissions.branch_id AND b.is_active IS TRUE)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_manual.terminals t WHERE t.submission_id=order_submissions.id)
  AND NOT EXISTS(SELECT 1 FROM public.orders o WHERE o.submission_id=order_submissions.id)
  AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=order_submissions.id)
  AND NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=order_submissions.id AND f.order_id IS NOT NULL)
  AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions s WHERE s.submission_id=order_submissions.id
   AND (s.abandoned_at IS NOT NULL OR (s.automatic_armed AND swiftpress_abandoned_drafts.lifecycle_enabled()
    AND s.disconnect_after<=clock_timestamp())))
  AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=order_submissions.id))
 WITH CHECK(false);
-- Permissive WITH CHECK clauses are ORed. Deny actual service-context Manual
-- mutations even if another policy (including a staff-subject policy) matches.
-- USING(true) preserves row locks. The unchanged foundation BEFORE trigger
-- forbids changing origin, so an old Manual row cannot evade this NEW-row check.
-- Registered/Guest rows and authenticated Branch Admin Leave retain their rules.
CREATE POLICY mr09_owner_manual_service_no_mutation ON public.order_submissions
 AS RESTRICTIVE FOR UPDATE TO swiftpress_function_owner
 USING(true)
 WITH CHECK(public.swiftpress_is_service_role_request() IS NOT TRUE OR origin IS DISTINCT FROM 'staff_initiated');
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM mr09_terminal_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members)
 UNION ALL(SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_terminal_members))
 OR EXISTS(SELECT nspacl FROM mr09_terminal_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public') THEN
  RAISE EXCEPTION 'Manual temporary authority restoration failed' USING ERRCODE='55000'; END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
