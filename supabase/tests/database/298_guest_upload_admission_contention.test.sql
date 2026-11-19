-- Catalog/authority regression; real contention and authorization calls are
-- separately executed by the task-owned Guest admission integration harness.
BEGIN;
SET LOCAL search_path=extensions,public,pg_catalog;
SELECT plan(12);
SELECT ok((SELECT proowner='swiftpress_function_owner'::regrole AND prosecdef
 AND proconfig=ARRAY['search_path=pg_catalog','statement_timeout=5s']
 FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),'private owner, security mode, search path and five-second SQL deadline retained');
SELECT ok((SELECT NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls FROM pg_roles WHERE rolname='swiftpress_function_owner'),'owner remains private without RLS bypass');
SELECT ok(NOT has_function_privilege('anon','public.admit_guest_draft_write(uuid,text,uuid,text)','EXECUTE'),'anonymous admission remains denied');
SELECT ok(NOT has_function_privilege('authenticated','public.admit_guest_draft_write(uuid,text,uuid,text)','EXECUTE'),'direct authenticated admission remains denied');
SELECT ok(has_function_privilege('service_role','public.admit_guest_draft_write(uuid,text,uuid,text)','EXECUTE'),'existing server facade retains admission access');
SELECT ok((SELECT prosrc LIKE '%configuration_locked_at IS NULL FOR UPDATE NOWAIT%' FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),'eligible exact parent lock remains mandatory and non-waiting');
SELECT ok((SELECT prosrc LIKE '%EXCEPTION WHEN lock_not_available THEN%' AND prosrc LIKE '%ERRCODE=''PT409''%' FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),'only lock contention maps to the established retryable business conflict');
SELECT ok((SELECT prosrc LIKE '%guest_session_id=p_session_id%' AND prosrc LIKE '%v_context:=public.get_guest_upload_context(p_session_id,p_access_token,p_submission_id)%' FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),'Guest identity/token/derived branch checks retained');
SELECT ok((SELECT prosrc LIKE '%EXISTS(SELECT 1 FROM public.orders%' AND prosrc LIKE '%EXISTS(SELECT 1 FROM public.payments%' FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),'order and payment finality checks retained');
SELECT ok((SELECT prosrc LIKE '%registration_blocked_at=clock_timestamp()%' AND prosrc LIKE '%logical_file_id IS NULL AND registration_blocked_at IS NULL AND writer=''guest_signed''%' AND prosrc LIKE '%next_storage_object_name%IS DISTINCT FROM p_object_path%' FROM pg_proc WHERE oid='public.admit_guest_draft_write(uuid,text,uuid,text)'::regprocedure),'stale-attempt fencing and exact authoritative upload identity retained');
SELECT ok((SELECT rolconfig @> ARRAY['statement_timeout=8s','lock_timeout=8s'] FROM pg_roles WHERE rolname='authenticator'),'authenticator statement/lock limits unchanged');
SELECT ok(NOT EXISTS(SELECT 1 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole AND member='postgres'::regrole AND grantor='postgres'::regrole),'temporary installer authority restored');
SELECT * FROM finish();
ROLLBACK;
