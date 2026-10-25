BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- Additive targeted correction. No activation, cleanup or coordinator changes.
-- 110000 moved 100000's body into this private helper; the public wrapper stays.
CREATE TEMP TABLE cp03a_guest_readiness_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
CREATE TEMP TABLE cp03a_guest_readiness_functions ON COMMIT DROP AS
 SELECT p.oid,to_jsonb(p)-'prosrc' AS metadata,p.prosrc FROM pg_proc p WHERE p.oid IN (
 'swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure,
 'public.abandoned_draft_schedule_ready()'::regprocedure,
 'public.coordinate_abandoned_draft_cleanup(integer,integer)'::regprocedure);
DO $guard$ BEGIN
 IF current_user<>'postgres'
  OR EXISTS(SELECT 1 FROM cp03a_guest_readiness_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication)
  OR (SELECT count(*) FROM cp03a_guest_readiness_functions)<>3
  OR EXISTS(SELECT 1 FROM pg_proc WHERE oid IN (SELECT oid FROM cp03a_guest_readiness_functions)
   AND (proowner<>'swiftpress_function_owner'::regrole OR NOT prosecdef))
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure),chr(13),''))<>'f37ec733c2512034f387bad7397567f7'
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='public.abandoned_draft_schedule_ready()'::regprocedure),chr(13),''))<>'625f67115e65c28d0a0698cf279b7d95'
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='public.coordinate_abandoned_draft_cleanup(integer,integer)'::regprocedure),chr(13),''))<>'7aa4e36818466f7a01dadd539872115a' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Protected Guest readiness baseline or installation authority requires review'; END IF;
END $guard$;
-- Temporary SET authority only, preserving existing ADMIN-only memberships.
-- No public-schema CREATE or new function/table EXECUTE/data grant is needed.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.legacy_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE c.singleton AND c.schedule_enabled AND c.lifecycle_enabled AND (
   EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.status='open' AND g.sanitized_at IS NULL AND g.submission_expires_at<=statement_timestamp()
    AND NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.guest_session_id=g.id
     AND (s.configuration_locked_at IS NOT NULL OR s.status<>'draft'
      OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
      OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id))))
   OR EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.status='anchored' AND g.sanitized_at IS NULL AND g.fallback_expires_at<=statement_timestamp()
    AND NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.guest_session_id=g.id
     AND (s.configuration_locked_at IS NOT NULL OR s.status<>'draft'
      OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
      OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id))))
   OR (c.eligibility_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE state='resolved'))
   OR (c.writer_model_accepted AND c.identity_mapping_ready AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain'))
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('prepared','receiving') AND state='uncertain')
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active' AND lease_until<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.reconciliation
    WHERE review_reason IS NULL AND next_check_at<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE retry_at<=statement_timestamp() AND (phase IN ('inventory','history') OR (phase='idle' AND next_start_at<=statement_timestamp())))
   OR (c.deletion_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp()))))
 $f$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_guest_readiness_members)
 UNION ALL (SELECT * FROM cp03a_guest_readiness_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
  OR EXISTS(SELECT 1 FROM cp03a_guest_readiness_functions b LEFT JOIN pg_proc p ON p.oid=b.oid
   WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata
    OR (p.oid<>'swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure AND p.prosrc IS DISTINCT FROM b.prosrc))
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure),chr(13),''))<>'ec996dac589262095d2fbfbf504b5068' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Protected Guest readiness metadata or authority restoration failed'; END IF;
END $post$;
COMMIT;
