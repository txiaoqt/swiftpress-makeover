-- Guest upload admission keeps its exact parent lock and all eligibility/fencing
-- checks. Busy drafts fail before waiting consumes the unchanged five-second
-- admission deadline. No public authority, pricing or writer-finality change.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE guest_admission_meta ON COMMIT DROP AS SELECT to_jsonb(p)-'prosrc' value FROM pg_proc p WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure;
CREATE TEMP TABLE guest_admission_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE guest_admission_schema ON COMMIT DROP AS SELECT nspowner,nspacl,has_schema_privilege('swiftpress_function_owner','public','CREATE') AS had_create FROM pg_namespace WHERE nspname='public';
DO $guard$ BEGIN
 IF current_user<>'postgres' OR md5(replace(pg_get_functiondef('public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),chr(13),''))<>'86971a4276b60aa4ed34a3653d7bc164'
 OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure AND proowner='swiftpress_function_owner'::regrole AND prosecdef AND proconfig=ARRAY['search_path=pg_catalog','statement_timeout=5s'])
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner' AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls)
 OR EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
 RAISE EXCEPTION 'Guest admission predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
DO $install$ BEGIN
 IF NOT (SELECT had_create FROM guest_admission_schema) THEN GRANT CREATE ON SCHEMA public TO swiftpress_function_owner; END IF;
END $install$;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION public.admit_guest_draft_write(p_session_id uuid, p_access_token text, p_submission_id uuid, p_object_path text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET statement_timeout TO '5s'
AS $function$
DECLARE v_context jsonb; v_attempt uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_session_id IS NULL OR p_submission_id IS NULL OR p_access_token IS NULL
  OR p_object_path IS NULL OR length(p_object_path)>1024 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact Guest capability required'; END IF;
 -- Admission must never wait behind another draft mutation until its deadline.
 -- Keep the exact authorized parent lock; contention is a retryable conflict.
 BEGIN
  PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id
   AND guest_session_id=p_session_id AND order_type='walk_in' AND status='draft'
   AND configuration_locked_at IS NULL FOR UPDATE NOWAIT;
 EXCEPTION WHEN lock_not_available THEN
  RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Guest upload admission is busy';
 END;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Guest write admission closed'; END IF;
 v_context:=public.get_guest_upload_context(p_session_id,p_access_token,p_submission_id);
 IF v_context->>'can_upload_more' IS DISTINCT FROM 'true'
  OR v_context->>'next_storage_object_name' IS DISTINCT FROM p_object_path THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Guest write identity unavailable'; END IF;
 IF v_context->>'photo_lifecycle_version'='1' THEN
  UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=clock_timestamp() WHERE submission_id=p_submission_id AND logical_file_id IS NULL AND registration_blocked_at IS NULL AND writer='guest_signed';
 END IF;
 INSERT INTO swiftpress_abandoned_drafts.writes(submission_id,logical_file_sequence,bucket,object_path,writer)
 VALUES(p_submission_id,split_part(p_object_path,'/',4)::integer,'order-files',p_object_path,'guest_signed') RETURNING attempt_id INTO v_attempt;
 RETURN v_attempt;
END $function$;
SET LOCAL ROLE postgres;
DO $restore$ BEGIN
 IF NOT (SELECT had_create FROM guest_admission_schema) THEN REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner; END IF;
END $restore$;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF (SELECT value FROM guest_admission_meta) IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM guest_admission_members) UNION ALL (SELECT * FROM guest_admission_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT nspowner,nspacl FROM pg_namespace WHERE nspname='public' EXCEPT SELECT nspowner,nspacl FROM guest_admission_schema) THEN
 RAISE EXCEPTION 'Guest admission authority drift' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
