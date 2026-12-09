-- Human-approved pre-upload finishing selection. Read-only, no file/quote/save gate changes.
BEGIN;
SET LOCAL lock_timeout='3s'; SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE finishing_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $g$ BEGIN IF has_schema_privilege('swiftpress_customer_configuration_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_customer_configuration_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer membership'; END IF; END $g$;
GRANT swiftpress_customer_configuration_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_customer_configuration_owner;
DO $g$ BEGIN IF has_schema_privilege('swiftpress_function_owner','public','CREATE') OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN RAISE EXCEPTION 'Unexpected installer membership'; END IF; END $g$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;

-- Existing configuration-owner policies start at first-upload branch locking.
-- Only read access is added. The internal engine retains exact owner/session/branch
-- checks; its Guest wrapper validates the access token before entering the engine.
CREATE POLICY order_submissions_preupload_finishing_owner_select ON public.order_submissions
FOR SELECT TO swiftpress_customer_configuration_owner
USING (status='draft' AND configuration_locked_at IS NULL AND service_code IN ('bw_print','colored_print')
 AND ((customer_id=public.current_profile_id() AND public.current_user_role()='customer'
       AND order_type='registered' AND guest_session_id IS NULL)
 OR (customer_id IS NULL AND order_type='walk_in' AND guest_session_id IS NOT NULL AND expires_at>clock_timestamp())));

CREATE FUNCTION public.document_finishing_options_engine(p_submission_id uuid,p_branch_id uuid,p_session_id uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_service text; v_branch uuid;
BEGIN
 IF p_submission_id IS NULL OR (p_branch_id IS NULL AND (p_session_id IS NOT NULL OR public.current_profile_id() IS NULL OR public.current_user_role() IS DISTINCT FROM 'customer'::public.user_role))
 OR (p_branch_id IS NOT NULL AND p_session_id IS NULL AND NOT public.swiftpress_manual_actor_for(p_submission_id,p_branch_id)) THEN
 RAISE EXCEPTION 'Active document draft authority is required' USING ERRCODE='42501'; END IF;
 SELECT s.service_code,s.branch_id INTO v_service,v_branch FROM public.order_submissions s
 WHERE s.id=p_submission_id AND s.service_code IN ('bw_print','colored_print') AND s.status='draft'
 AND s.configuration_locked_at IS NULL
 AND ((p_branch_id IS NULL AND s.customer_id=public.current_profile_id() AND s.order_type='registered' AND s.guest_session_id IS NULL)
 OR (p_branch_id IS NOT NULL AND s.branch_id=p_branch_id AND s.customer_id IS NULL AND s.order_type='walk_in'
 AND ((p_session_id IS NOT NULL AND s.guest_session_id=p_session_id AND s.expires_at>clock_timestamp())
 OR (p_session_id IS NULL AND public.swiftpress_manual_actor_for(s.id,p_branch_id)))));
 IF v_service IS NULL THEN RAISE EXCEPTION 'Document finishing options are unavailable' USING ERRCODE='P0002'; END IF;
 RETURN jsonb_build_object('submission_id',p_submission_id,'branch_id',v_branch,'service_code',v_service,'finishing_availability',public.swiftpress_finishing_availability(p_submission_id));
END $f$;
ALTER FUNCTION public.document_finishing_options_engine(uuid,uuid,uuid) OWNER TO swiftpress_customer_configuration_owner;
SET LOCAL ROLE swiftpress_customer_configuration_owner;
REVOKE ALL ON FUNCTION public.document_finishing_options_engine(uuid,uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.document_finishing_options_engine(uuid,uuid,uuid) TO swiftpress_function_owner;

CREATE FUNCTION public.get_registered_customer_document_finishing_options(p_submission_id uuid) RETURNS jsonb
LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT public.document_finishing_options_engine(p_submission_id,NULL,NULL);
$f$;
REVOKE ALL ON FUNCTION public.get_registered_customer_document_finishing_options(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_registered_customer_document_finishing_options(uuid) TO authenticated;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_guest_document_finishing_options(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_session jsonb;
BEGIN
 v_session:=public.validate_guest_access_token(p_session_id,p_access_token);
 RETURN public.document_finishing_options_engine(p_submission_id,(v_session->>'branch_id')::uuid,p_session_id);
END $f$;
REVOKE ALL ON FUNCTION public.get_guest_document_finishing_options(uuid,text,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_guest_document_finishing_options(uuid,text,uuid) TO service_role;
RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.get_manual_document_finishing_options(p_submission_id uuid) RETURNS jsonb
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_branch uuid;
BEGIN
 v_branch:=swiftpress_manual.staff_scope(p_submission_id);
 IF EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id) THEN RAISE EXCEPTION 'Manual terminal submission cannot resume configuration' USING ERRCODE='55000'; END IF;
 RETURN public.document_finishing_options_engine(p_submission_id,v_branch,NULL);
END $f$;
REVOKE ALL ON FUNCTION public.get_manual_document_finishing_options(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_manual_document_finishing_options(uuid) TO authenticated;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_customer_configuration_owner;
REVOKE swiftpress_customer_configuration_owner FROM postgres GRANTED BY postgres;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $g$ BEGIN IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM finishing_members) UNION ALL (SELECT * FROM finishing_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Installer memberships changed'; END IF; END $g$;
NOTIFY pgrst,'reload schema';
COMMIT;
