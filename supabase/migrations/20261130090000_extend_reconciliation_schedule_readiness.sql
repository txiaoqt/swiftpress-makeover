BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED additive correction. No Storage mutations, grants or model approval.
CREATE TEMP TABLE cp03a_readiness_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_readiness_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Readiness installation authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
-- Requires unapplied reconciliation 190000. Uses cp03a_reconciliation_due,
-- an indexed EXISTS probe; no new job, dispatch, Storage operation or grants.
CREATE OR REPLACE FUNCTION public.abandoned_draft_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE c.singleton AND c.schedule_enabled AND c.lifecycle_enabled AND (
   EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='open' AND sanitized_at IS NULL AND submission_expires_at<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='anchored' AND sanitized_at IS NULL AND fallback_expires_at<=statement_timestamp())
   OR (c.eligibility_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE state='resolved'))
   OR (c.writer_model_accepted AND c.identity_mapping_ready AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain'))
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('prepared','receiving') AND state='uncertain')
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active' AND lease_until<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.reconciliation
    WHERE review_reason IS NULL AND next_check_at<=statement_timestamp())
   OR (c.deletion_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp()))))
 $f$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_readiness_members)
 UNION ALL (SELECT * FROM cp03a_readiness_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Readiness security restoration failed'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled
  OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Readiness preparation must remain disabled'; END IF;
END $post$;
COMMIT;
