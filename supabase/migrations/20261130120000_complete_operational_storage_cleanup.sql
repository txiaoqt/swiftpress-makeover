BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED: Architecture review required. Operational API absence only.
-- No physical-erasure receipt, legacy eligibility expansion, or activation.
CREATE TEMP TABLE cp03a_operational_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_operational_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled
   OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review')) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Operational cleanup requires disabled, reviewed installation'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

CREATE TABLE swiftpress_abandoned_draft_discovery.operational_results (
 execution_id uuid PRIMARY KEY REFERENCES swiftpress_abandoned_drafts.executions(id),
 claim_id uuid NOT NULL, attempt_id uuid NOT NULL REFERENCES swiftpress_abandoned_drafts.cleanup_queue(file_id),
 manifest_digest text NOT NULL CHECK(manifest_digest~'^[0-9a-f]{64}$'),
 manifest jsonb NOT NULL, outcome text NOT NULL CHECK(outcome IN ('acknowledged','rejected','uncertain','identity_mismatch')),
 evidence jsonb NOT NULL CHECK(jsonb_typeof(evidence)='object' AND octet_length(evidence::text)<=20000),
 recorded_at timestamptz NOT NULL DEFAULT clock_timestamp(), operational_completed_at timestamptz,
 physical_erasure boolean NOT NULL DEFAULT false CHECK(NOT physical_erasure),
 CHECK((operational_completed_at IS NOT NULL)=(outcome='acknowledged'))
);
ALTER TABLE swiftpress_abandoned_draft_discovery.operational_results ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_draft_discovery.operational_results FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_draft_discovery.operational_results TO swiftpress_function_owner USING(true) WITH CHECK(true);
CREATE TRIGGER cp03a_operational_history BEFORE UPDATE OR DELETE ON swiftpress_abandoned_draft_discovery.operational_results
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_drafts.guard_reconciliation_history();
REVOKE ALL ON swiftpress_abandoned_draft_discovery.operational_results FROM PUBLIC,anon,authenticated,service_role;

-- Compose the accepted eligibility, manifest, writer fences and reference locks.
-- Old callers lose claim authority: a mixed application/database release fails closed.
CREATE FUNCTION public.claim_abandoned_operational_cleanup() RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE result jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND writer_model_accepted) THEN RETURN NULL; END IF;
 result:=public.claim_abandoned_eventual_cleanup();
 IF result IS NULL THEN RETURN NULL; END IF;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
  JOIN swiftpress_abandoned_drafts.coordinator c ON c.singleton
  WHERE w.attempt_id=(result->>'attempt_id')::uuid AND c.writer_model_accepted
   AND w.storage_model_digest=c.writer_model_image_digest) THEN
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='review',blocked_reason='operational_model_review'
   WHERE execution_id=(result->>'execution_id')::uuid;
  UPDATE swiftpress_abandoned_drafts.executions SET state='review',ended_at=clock_timestamp()
   WHERE id=(result->>'execution_id')::uuid;
  RETURN NULL;
 END IF;
 RETURN result||jsonb_build_object('protocol',2);
END $f$;
CREATE FUNCTION public.recheck_abandoned_operational_cleanup(p_execution uuid,p_claim uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 RETURN EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND writer_model_accepted)
  AND public.recheck_abandoned_eventual_cleanup(p_execution,p_claim)
  AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q
   JOIN swiftpress_abandoned_drafts.writes w ON w.attempt_id=q.file_id
   JOIN swiftpress_abandoned_drafts.coordinator c ON c.singleton
   WHERE q.execution_id=p_execution AND q.claim_id=p_claim AND w.storage_model_digest=c.writer_model_image_digest);
END $f$;

-- Service observations are trusted executor input, not provider-signed evidence.
-- Browser roles cannot submit evidence; neither a boolean alone nor a generic 404
-- can finalize. Provider identity response, catalog absence and all original
-- protection predicates must agree under submission/path locks. Keep tombstones.
CREATE FUNCTION public.finish_abandoned_operational_cleanup(p_execution uuid,p_claim uuid,p_outcome text,p_evidence jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record; previous record; obj jsonb; accepted boolean:=false; final_outcome text:=p_outcome;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_execution IS NULL OR p_claim IS NULL OR p_outcome IS NULL
  OR p_outcome NOT IN ('acknowledged','rejected','uncertain','identity_mismatch')
  OR jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' OR octet_length(p_evidence::text)>20000
  OR p_evidence->'protocol' IS DISTINCT FROM '2'::jsonb
  OR p_evidence->>'provider_version' IS DISTINCT FROM '1.80.2'
  OR p_evidence->'physical_erasure' IS DISTINCT FROM 'false'::jsonb
  OR jsonb_typeof(p_evidence->'absent') IS DISTINCT FROM 'boolean' THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid operational evidence'; END IF;
 SELECT * INTO q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE execution_id=p_execution AND claim_id=p_claim AND eventual_policy;
 IF NOT FOUND THEN RETURN jsonb_build_object('recorded',false,'completed',false); END IF;
 -- Match the accepted lock order: submission, immutable queue, sorted paths.
 PERFORM 1 FROM public.order_submissions WHERE id=q.submission_id FOR UPDATE;
 SELECT * INTO q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=q.file_id FOR UPDATE;
 SELECT * INTO previous FROM swiftpress_abandoned_draft_discovery.operational_results WHERE execution_id=p_execution;
 IF FOUND THEN
  RETURN jsonb_build_object('recorded',previous.claim_id=p_claim AND previous.evidence=p_evidence
   AND (previous.outcome=p_outcome OR (p_outcome='acknowledged' AND previous.outcome='uncertain')),
   'completed',previous.operational_completed_at IS NOT NULL);
 END IF;
 IF q.state<>'leased' OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions
  WHERE id=p_execution AND state='active') THEN RETURN jsonb_build_object('recorded',false,'completed',false); END IF;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[q.manifest->>'path']);
 IF p_outcome='acknowledged' THEN
  IF p_evidence->'absent' IS DISTINCT FROM 'true'::jsonb
   OR (p_evidence->'absence_response' IS DISTINCT FROM '{"http_status":400,"status":404,"code":"NoSuchKey"}'::jsonb
    AND p_evidence->'absence_response' IS DISTINCT FROM '{"http_status":404,"status":404,"code":"NoSuchKey"}'::jsonb)
   OR p_evidence->'response'->'status' IS DISTINCT FROM '200'::jsonb
   OR jsonb_typeof(p_evidence->'response'->'objects') IS DISTINCT FROM 'array' THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact provider deletion and absence required'; END IF;
  IF jsonb_array_length(p_evidence->'response'->'objects')<>1 THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='One exact provider deletion required'; END IF;
  obj:=p_evidence->'response'->'objects'->0;
  IF obj->>'id' IS DISTINCT FROM q.manifest->>'object_id'
   OR obj->>'bucket_id' IS DISTINCT FROM 'order-files'
   OR obj->>'name' IS DISTINCT FROM q.manifest->>'path'
   OR obj->>'version' IS DISTINCT FROM q.manifest->>'storage_version'
   OR obj->'metadata'->'size' IS DISTINCT FROM q.manifest->'bytes' THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Provider deletion identity mismatch'; END IF;
  accepted:=EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled
    AND eligibility_enabled AND deletion_enabled AND identity_mapping_ready AND writer_boundary_enabled AND writer_model_accepted)
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE id=p_execution AND state='active' AND lease_until>clock_timestamp())
   AND swiftpress_abandoned_draft_discovery.operational_due(q.file_id) IS NOT DISTINCT FROM q.due_at
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=q.file_id AND registration_blocked_at IS NOT NULL
    AND storage_model_digest=(SELECT writer_model_image_digest FROM swiftpress_abandoned_drafts.coordinator WHERE singleton))
   AND NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=q.manifest->>'path');
  IF NOT accepted THEN final_outcome:='uncertain'; END IF;
 END IF;
 IF NOT public.observe_abandoned_eventual_cleanup(p_execution,p_claim,final_outcome) THEN RETURN jsonb_build_object('recorded',false,'completed',false); END IF;
 INSERT INTO swiftpress_abandoned_draft_discovery.operational_results(execution_id,claim_id,attempt_id,manifest_digest,
  manifest,outcome,evidence,operational_completed_at)
 VALUES(p_execution,p_claim,q.file_id,q.manifest_digest,q.manifest,final_outcome,p_evidence,CASE WHEN accepted THEN clock_timestamp() END);
 -- Never replay a DELETE automatically, even after a rejection or a crash.
 -- Successful operational completion is distinct from permanent-finality done.
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason=CASE WHEN accepted THEN 'operational_complete' ELSE 'operational_review' END
  WHERE file_id=q.file_id;
 UPDATE swiftpress_abandoned_drafts.executions SET state=CASE WHEN accepted THEN 'done' ELSE 'review' END WHERE id=p_execution;
 RETURN jsonb_build_object('recorded',true,'completed',accepted);
END $f$;
REVOKE ALL ON FUNCTION public.claim_abandoned_eventual_cleanup(),public.recheck_abandoned_eventual_cleanup(uuid,uuid),
 public.observe_abandoned_eventual_cleanup(uuid,uuid,text) FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.claim_abandoned_operational_cleanup(),public.recheck_abandoned_operational_cleanup(uuid,uuid),
 public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_abandoned_operational_cleanup(),public.recheck_abandoned_operational_cleanup(uuid,uuid),
 public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_operational_members)
 UNION ALL (SELECT * FROM cp03a_operational_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Operational installer authority not restored'; END IF;
 IF EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid IN ('public.claim_abandoned_operational_cleanup()'::regprocedure,
  'public.recheck_abandoned_operational_cleanup(uuid,uuid)'::regprocedure,
  'public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)'::regprocedure)
  AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
   OR NOT ('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
   OR has_function_privilege('anon',p.oid,'EXECUTE') OR has_function_privilege('authenticated',p.oid,'EXECUTE')
   OR NOT has_function_privilege('service_role',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Operational RPC authority mismatch'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled
  OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Operational cleanup must remain disabled'; END IF;
END $post$;
COMMIT;
