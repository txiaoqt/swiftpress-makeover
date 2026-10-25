BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';

-- Extend existing version-pinned CP03A retries to managed Guest attempts.
-- This is NOT a general legacy-Storage deletion authorization.
-- The existing operational_due() still protects active drafts, participants,
-- ongoing analysis, referenced files, orders, and payments.

CREATE TEMP TABLE cp03a_guest_retry_members ON COMMIT DROP AS
  SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;

DO $guard$
BEGIN
 IF current_user <> 'postgres'
    OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
    OR EXISTS(SELECT 1 FROM cp03a_guest_retry_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
    OR to_regprocedure('swiftpress_abandoned_draft_discovery.retry_path_due(uuid)') IS NULL
    OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active')
 THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Guest retry baseline requires review';
 END IF;
END $guard$;

GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;

-- Mechanical predicate-only change; do not replace any other protections.
DO $change$
DECLARE
  old_definition text;
  old_predicate text := 'WHERE rw.attempt_id=p_attempt AND rw.managed AND rs.order_type=''registered'' AND rs.guest_session_id IS NULL';
  new_predicate text := 'WHERE rw.attempt_id=p_attempt AND rw.managed AND ((rs.order_type=''registered'' AND rs.guest_session_id IS NULL) OR (rs.order_type=''walk_in'' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))';
BEGIN
  old_definition := replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.retry_path_due(uuid)'::regprocedure),chr(13),'');
  IF (length(old_definition)-length(replace(old_definition,old_predicate,'')))/length(old_predicate) <> 1 THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed retry eligibility definition drift';
  END IF;
  EXECUTE replace(old_definition,old_predicate,new_predicate);
END $change$;

RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;

DO $post$
BEGIN
 IF EXISTS(
   (SELECT roleid,member,grantor,admin_option,inherit_option,set_option
      FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
    EXCEPT SELECT * FROM cp03a_guest_retry_members)
   UNION ALL
   (SELECT * FROM cp03a_guest_retry_members
    EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
      FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole)
 ) OR
 (SELECT p.proowner <> 'swiftpress_function_owner'::regrole OR NOT p.prosecdef
   FROM pg_proc p
   WHERE p.oid='swiftpress_abandoned_draft_discovery.retry_path_due(uuid)'::regprocedure)
 THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Guest retry security-owner postcondition failed';
 END IF;
END $post$;

COMMIT;
