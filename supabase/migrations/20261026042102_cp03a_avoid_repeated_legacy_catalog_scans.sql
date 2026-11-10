BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE cp03a_queue_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres'
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_queue_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
 THEN RAISE EXCEPTION 'CP03A queue optimization authority mismatch'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
DO $patch$
DECLARE def text; old_fragment text; new_fragment text;
BEGIN
 def:=replace(pg_get_functiondef('public.claim_abandoned_operational_retry()'::regprocedure),chr(13),'');
 old_fragment:=$old$ PERFORM swiftpress_abandoned_draft_discovery.admit_due_legacy_objects();
 FOR qr IN SELECT * FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy AND state='review'$old$;
 new_fragment:=$new$ -- Bounded discovery is needed only when no currently claimable retry exists.
 -- Never rescan the entire legacy catalog between independent ready claims.
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q
  WHERE q.eventual_policy AND q.state='review'
   AND q.blocked_reason IN ('eventual_pending','eventual_retry_pending','operational_complete','operational_review',
     'eventual_identity_or_protection_review','executor_finality_unknown')
   AND q.next_attempt_at<=statement_timestamp())
 THEN PERFORM swiftpress_abandoned_draft_discovery.admit_due_legacy_objects(); END IF;
 FOR qr IN SELECT * FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy AND state='review'$new$;
 IF (length(def)-length(replace(def,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION 'CP03A claim optimization baseline drift'; END IF;
 EXECUTE replace(def,old_fragment,new_fragment);
END $patch$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
   WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_queue_members)
 UNION ALL (SELECT * FROM cp03a_queue_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
   WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'CP03A queue optimization privilege drift'; END IF;
END $post$;
COMMIT;