BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE cp03a_fix_members ON COMMIT DROP AS SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM cp03a_fix_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
 OR position('SELECT * INTO f FROM public.order_files' in pg_get_functiondef('swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()'::regprocedure))=0
 THEN RAISE EXCEPTION 'CP03A restricted column baseline drift'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
DO $patch$ DECLARE d text; BEGIN
d:=pg_get_functiondef('swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()'::regprocedure);
IF position('SELECT * INTO f FROM public.order_files' in d)=0 THEN RAISE EXCEPTION 'Bridge source mismatch'; END IF;
EXECUTE replace(d,'SELECT * INTO f FROM public.order_files','SELECT id,submission_id,deleted_at,cleanup_claimed_at,order_id,original_bucket,original_object_path,preview_object_path INTO f FROM public.order_files');
END $patch$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_fix_members)
 UNION ALL (SELECT * FROM cp03a_fix_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'Restricted role drift'; END IF;
END $post$;
COMMIT;