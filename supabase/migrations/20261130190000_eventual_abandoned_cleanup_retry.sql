BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- Eventual operational cleanup only. Each observation/DELETE gets a fresh
-- immutable generation. Existing manifests, writer receipts and outcomes remain.
CREATE TEMP TABLE cp03a_retry_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
CREATE TEMP TABLE cp03a_retry_flags ON COMMIT DROP AS SELECT to_jsonb(c) value FROM swiftpress_abandoned_drafts.coordinator c;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_retry_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE eligibility_enabled OR deletion_enabled OR schedule_enabled)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active')
  OR to_regprocedure('public.finish_abandoned_operational_cleanup(uuid,uuid,text,jsonb)') IS NULL
  OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner' AND NOT rolcanlogin AND NOT rolsuper
   AND NOT rolinherit AND NOT rolbypassrls AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Eventual retry installation baseline requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE TABLE swiftpress_abandoned_draft_discovery.retry_attempts (
 execution_id uuid PRIMARY KEY REFERENCES swiftpress_abandoned_drafts.executions(id),
 claim_id uuid NOT NULL UNIQUE, attempt_id uuid NOT NULL REFERENCES swiftpress_abandoned_drafts.cleanup_queue(file_id),
 generation bigint NOT NULL CHECK(generation>0), manifest jsonb NOT NULL, manifest_digest text NOT NULL,
 probe_only boolean NOT NULL, created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 dispatch_before timestamptz NOT NULL, checked_at timestamptz, dispatched_at timestamptz,
 finished_at timestamptz, outcome text CHECK(outcome IN ('absent','acknowledged','rejected','uncertain','identity_mismatch','protected')),
 evidence jsonb CHECK(evidence IS NULL OR (jsonb_typeof(evidence)='object' AND octet_length(evidence::text)<=20000)),
 physical_erasure boolean NOT NULL DEFAULT false CHECK(NOT physical_erasure),
 UNIQUE(attempt_id,generation), CHECK((finished_at IS NULL)=(outcome IS NULL))
);
CREATE INDEX cp03a_retry_root ON swiftpress_abandoned_draft_discovery.retry_attempts(attempt_id,generation DESC);
ALTER TABLE swiftpress_abandoned_draft_discovery.retry_attempts ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_draft_discovery.retry_attempts FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_draft_discovery.retry_attempts TO swiftpress_function_owner USING(true) WITH CHECK(true);
REVOKE ALL ON swiftpress_abandoned_draft_discovery.retry_attempts FROM PUBLIC,anon,authenticated,service_role;
CREATE FUNCTION swiftpress_abandoned_draft_discovery.guard_retry_attempt() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Retry attempt history is permanent'; END IF;
 IF (NEW.execution_id,NEW.claim_id,NEW.attempt_id,NEW.generation,NEW.manifest,NEW.manifest_digest,NEW.probe_only,NEW.created_at,NEW.dispatch_before)
  IS DISTINCT FROM (OLD.execution_id,OLD.claim_id,OLD.attempt_id,OLD.generation,OLD.manifest,OLD.manifest_digest,OLD.probe_only,OLD.created_at,OLD.dispatch_before)
  OR (OLD.finished_at IS NOT NULL AND NEW IS DISTINCT FROM OLD)
  OR (OLD.checked_at IS NOT NULL AND NEW.checked_at IS DISTINCT FROM OLD.checked_at)
  OR (OLD.dispatched_at IS NOT NULL AND NEW.dispatched_at IS DISTINCT FROM OLD.dispatched_at) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Retry generation and outcome are immutable'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER cp03a_retry_history BEFORE UPDATE OR DELETE ON swiftpress_abandoned_draft_discovery.retry_attempts
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_draft_discovery.guard_retry_attempt();

CREATE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid) RETURNS timestamptz
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
 FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
 JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
 WHERE rw.attempt_id=p_attempt AND rw.managed AND rs.order_type='registered' AND rs.guest_session_id IS NULL
  AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
  AND rw.storage_model_digest=rc.writer_model_image_digest
  AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow WHERE ow.submission_id=rs.id AND
   (NOT ow.managed OR (ow.writer_phase='storage_accepted' AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest)))
$f$;

CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_retry(p_attempt uuid,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE rw record; due timestamptz; m jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled AND eligibility_enabled) THEN RETURN false; END IF;
 SELECT * INTO rw FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt AND managed;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=rw.submission_id FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[rw.object_path]);
 due:=swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt);
 IF due IS NULL OR p_bytes IS NULL OR p_bytes<0 OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
  OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=rw.object_path
   AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text) THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_attempt) THEN
  -- Never replace the first immutable manifest or an attempt/outcome. A fresh
  -- worker will pin the latest actual tuple under the same authorization locks.
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
   next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=p_attempt AND eventual_policy AND state='review'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE attempt_id=p_attempt AND finished_at IS NULL);
  RETURN FOUND;
 END IF;
 UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=coalesce(registration_blocked_at,clock_timestamp()) WHERE attempt_id=p_attempt;
 m:=jsonb_build_object('policy','eventual_observation','bucket','order-files','path',rw.object_path,'object_id',p_id,
  'storage_version',p_version,'bytes',p_bytes,'attempt_id',p_attempt,'submission_id',rw.submission_id,
  'file_sequence',rw.logical_file_sequence,'resource_kind',CASE WHEN rw.writer='validator' THEN 'orphan_preview' ELSE 'orphan_original' END,
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',rw.object_path,'object_id',p_id,'storage_version',p_version,'evidence_id',p_attempt)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(p_attempt,rw.submission_id,due,m,encode(sha256(convert_to(m::text,'UTF8')),'hex'),m->>'resource_kind',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

CREATE FUNCTION public.claim_abandoned_operational_retry() RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE qr record; ar record; obj record; due timestamptz; m jsonb; eid uuid:=gen_random_uuid(); cid uuid:=gen_random_uuid(); gen bigint; probe boolean;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled AND eligibility_enabled
  AND deletion_enabled AND writer_model_accepted AND identity_mapping_ready AND writer_boundary_enabled) THEN RETURN NULL; END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN RETURN NULL; END IF;
 -- A worker cannot dispatch after its absolute 30-second authorization. Its
 -- five-second HTTP budget has ended before this two-minute lease is recovered.
 -- This recovers an operational REQUEST, never infers writer/physical finality.
 FOR ar IN SELECT a.* FROM swiftpress_abandoned_draft_discovery.retry_attempts a
  JOIN swiftpress_abandoned_drafts.executions e ON e.id=a.execution_id
  WHERE a.finished_at IS NULL AND e.lease_until<=clock_timestamp() LOOP
  PERFORM 1 FROM public.order_submissions WHERE id=(SELECT submission_id FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=ar.attempt_id) FOR UPDATE;
  PERFORM 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=ar.attempt_id FOR UPDATE;
  PERFORM 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE execution_id=ar.execution_id AND finished_at IS NULL FOR UPDATE;
  IF NOT FOUND THEN CONTINUE; END IF;
  UPDATE swiftpress_abandoned_draft_discovery.retry_attempts SET finished_at=clock_timestamp(),outcome='uncertain',
   evidence='{"protocol":3,"physical_erasure":false,"recovery":"worker_lease_expired"}' WHERE execution_id=ar.execution_id;
  UPDATE swiftpress_abandoned_drafts.executions SET state='done',ended_at=coalesce(ended_at,clock_timestamp()) WHERE id=ar.execution_id;
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET next_attempt_at=clock_timestamp()+interval '15 minutes',blocked_reason='eventual_retry_pending' WHERE file_id=ar.attempt_id;
 END LOOP;
 -- Existing operational uncertainty can be retried without rewriting its
 -- append-only result. Non-operational review exclusions remain untouched.
 UPDATE swiftpress_abandoned_drafts.executions e SET state='done',ended_at=coalesce(ended_at,clock_timestamp())
 WHERE e.state='review' AND e.lease_until<=clock_timestamp() AND EXISTS(
  SELECT 1 FROM swiftpress_abandoned_draft_discovery.operational_results r WHERE r.execution_id=e.id AND NOT r.physical_erasure);
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review')) THEN RETURN NULL; END IF;
 FOR qr IN SELECT * FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy AND state='review'
  AND blocked_reason IN ('eventual_pending','eventual_retry_pending','operational_complete','operational_review','eventual_identity_or_protection_review','executor_finality_unknown')
  AND next_attempt_at<=statement_timestamp() ORDER BY next_attempt_at,file_id LIMIT 10 LOOP
  PERFORM 1 FROM public.order_submissions WHERE id=qr.submission_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE; END IF;
  PERFORM 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=qr.file_id FOR UPDATE;
  PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[qr.manifest->>'path']);
  due:=swiftpress_abandoned_draft_discovery.retry_path_due(qr.file_id);
  IF due IS NULL THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_protected' WHERE file_id=qr.file_id; CONTINUE;
  END IF;
  SELECT id,version,metadata INTO obj FROM storage.objects WHERE bucket_id='order-files' AND name=qr.manifest->>'path';
  probe:=NOT FOUND;
  IF NOT probe AND (obj.version IS NULL OR obj.metadata->>'size' !~ '^[0-9]+$' OR obj.metadata->>'size' IS NULL) THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET next_attempt_at=clock_timestamp()+interval '15 minutes' WHERE file_id=qr.file_id; CONTINUE;
  END IF;
  m:=qr.manifest||CASE WHEN probe THEN '{}'::jsonb ELSE jsonb_build_object('object_id',obj.id,'storage_version',obj.version,'bytes',(obj.metadata->>'size')::bigint) END;
  m:=m||jsonb_build_object('objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',m->>'path',
   'object_id',m->>'object_id','storage_version',m->>'storage_version','evidence_id',qr.file_id)));
  SELECT coalesce(max(generation),0)+1 INTO gen FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE attempt_id=qr.file_id;
  INSERT INTO swiftpress_abandoned_drafts.executions(id,state,lease_until) VALUES(eid,'active',clock_timestamp()+interval '2 minutes');
  INSERT INTO swiftpress_abandoned_draft_discovery.retry_attempts(execution_id,claim_id,attempt_id,generation,manifest,manifest_digest,probe_only,dispatch_before)
  VALUES(eid,cid,qr.file_id,gen,m,encode(sha256(convert_to(m::text,'UTF8')),'hex'),probe,clock_timestamp()+interval '30 seconds');
  RETURN m||jsonb_build_object('protocol',3,'execution_id',eid,'claim_id',cid,'probe_only',probe,
   'dispatch_before',(SELECT dispatch_before FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE execution_id=eid));
 END LOOP;
 RETURN NULL;
END $f$;

CREATE FUNCTION public.dispatch_abandoned_operational_retry(p_execution uuid,p_claim uuid,p_deleting boolean) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE ar record; qr record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT a.*,q.submission_id INTO ar FROM swiftpress_abandoned_draft_discovery.retry_attempts a
 JOIN swiftpress_abandoned_drafts.cleanup_queue q ON q.file_id=a.attempt_id WHERE a.execution_id=p_execution AND a.claim_id=p_claim;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=ar.submission_id FOR UPDATE;
 PERFORM 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=ar.attempt_id FOR UPDATE;
 SELECT * INTO ar FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE execution_id=p_execution FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[ar.manifest->>'path']);
 IF p_deleting IS NULL OR ar.checked_at IS NOT NULL OR ar.finished_at IS NOT NULL OR ar.dispatch_before<=clock_timestamp()
  OR swiftpress_abandoned_draft_discovery.retry_path_due(ar.attempt_id) IS NULL
  OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled)
  OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE id=p_execution AND state='active' AND lease_until>clock_timestamp()) THEN RETURN false; END IF;
 IF p_deleting THEN
  IF ar.probe_only OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=ar.manifest->>'path'
   AND id=(ar.manifest->>'object_id')::uuid AND version::text=ar.manifest->>'storage_version' AND metadata->>'size'=ar.manifest->>'bytes') THEN RETURN false; END IF;
 ELSIF EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=ar.manifest->>'path') THEN RETURN false;
 END IF;
 UPDATE swiftpress_abandoned_draft_discovery.retry_attempts SET checked_at=clock_timestamp(),
  dispatched_at=CASE WHEN p_deleting THEN clock_timestamp() END WHERE execution_id=p_execution;
 RETURN true;
END $f$;

CREATE FUNCTION public.finish_abandoned_operational_retry(p_execution uuid,p_claim uuid,p_outcome text,p_evidence jsonb) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE ar record; eligible boolean; absent_ok boolean; obj jsonb; result text:=p_outcome;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_outcome IS NULL OR p_outcome NOT IN ('absent','acknowledged','rejected','uncertain','identity_mismatch','protected')
  OR jsonb_typeof(p_evidence) IS DISTINCT FROM 'object' OR octet_length(p_evidence::text)>20000
  OR p_evidence->'protocol' IS DISTINCT FROM '3'::jsonb OR p_evidence->'physical_erasure' IS DISTINCT FROM 'false'::jsonb THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid eventual retry observation'; END IF;
 SELECT a.*,q.submission_id INTO ar FROM swiftpress_abandoned_draft_discovery.retry_attempts a
 JOIN swiftpress_abandoned_drafts.cleanup_queue q ON q.file_id=a.attempt_id WHERE a.execution_id=p_execution AND a.claim_id=p_claim;
 IF NOT FOUND THEN RETURN jsonb_build_object('recorded',false,'completed',false); END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=ar.submission_id FOR UPDATE;
 PERFORM 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=ar.attempt_id FOR UPDATE;
 SELECT * INTO ar FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE execution_id=p_execution FOR UPDATE;
 IF ar.finished_at IS NOT NULL THEN RETURN jsonb_build_object('recorded',ar.evidence=p_evidence,'completed',ar.outcome IN ('absent','acknowledged')); END IF;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[ar.manifest->>'path']);
 eligible:=swiftpress_abandoned_draft_discovery.retry_path_due(ar.attempt_id) IS NOT NULL;
 absent_ok:=ar.checked_at IS NOT NULL AND p_evidence->'absent'='true'::jsonb AND
  p_evidence->'absence_response' IN ('{"http_status":400,"status":404,"code":"NoSuchKey"}'::jsonb,'{"http_status":404,"status":404,"code":"NoSuchKey"}'::jsonb)
  AND NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files' AND name=ar.manifest->>'path');
 IF p_outcome='acknowledged' THEN
  obj:=p_evidence->'response'->'objects'->0;
  IF ar.dispatched_at IS NULL OR p_evidence->'response'->'status' IS DISTINCT FROM '200'::jsonb
   OR jsonb_typeof(p_evidence->'response'->'objects') IS DISTINCT FROM 'array'
   OR jsonb_array_length(p_evidence->'response'->'objects')<>1
   OR obj->>'id' IS DISTINCT FROM ar.manifest->>'object_id' OR obj->>'version' IS DISTINCT FROM ar.manifest->>'storage_version'
   OR obj->>'bucket_id' IS DISTINCT FROM 'order-files' OR obj->>'name' IS DISTINCT FROM ar.manifest->>'path'
   OR obj->'metadata'->'size' IS DISTINCT FROM ar.manifest->'bytes' THEN
   RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact-generation deletion observation required'; END IF;
 END IF;
 IF NOT eligible THEN result:='protected';
 ELSIF p_outcome IN ('absent','acknowledged') AND NOT coalesce(absent_ok,false) THEN result:='uncertain'; END IF;
 UPDATE swiftpress_abandoned_draft_discovery.retry_attempts SET finished_at=clock_timestamp(),outcome=result,evidence=p_evidence WHERE execution_id=p_execution;
 UPDATE swiftpress_abandoned_drafts.executions SET state='done',ended_at=coalesce(ended_at,clock_timestamp()) WHERE id=p_execution;
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason=CASE WHEN result='protected' THEN 'eventual_protected'
  WHEN result IN ('absent','acknowledged') THEN 'operational_complete' ELSE 'eventual_retry_pending' END,
  eventual_failures=CASE WHEN result IN ('absent','acknowledged') THEN 0 ELSE least(eventual_failures+1,1000000) END,
  next_attempt_at=clock_timestamp()+CASE WHEN result IN ('absent','acknowledged') THEN interval '24 hours'
   ELSE make_interval(mins=>least(240,15*(1<<least(eventual_failures,4)))) END WHERE file_id=ar.attempt_id;
 RETURN jsonb_build_object('recorded',true,'completed',result IN ('absent','acknowledged'));
END $f$;

-- Rediscovery keeps the immutable FIRST identity and append-only observation
-- history. Actual current identity is authorized separately for each generation.
DO $discovery$ DECLARE definition text; old_fragment text; BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF d.object_id IS NOT NULL AND (d.object_id IS DISTINCT FROM o.object_id OR d.storage_version IS DISTINCT FROM o.storage_version) THEN
   c:='identity_mismatch';
  ELSIF w.attempt_id IS NOT NULL THEN
   IF w.storage_object_id IS DISTINCT FROM o.object_id OR w.storage_version IS DISTINCT FROM o.storage_version THEN c:='identity_mismatch';
   ELSIF fid IS NULL THEN
    due:=swiftpress_abandoned_draft_discovery.operational_due(w.attempt_id);
    IF due IS NOT NULL THEN
     c:='eligible_candidate';
     PERFORM swiftpress_abandoned_draft_discovery.queue_operational(w.attempt_id,o.object_id,o.storage_version,o.bytes);
    END IF;
   END IF;
  END IF;
$old$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1 THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Discovery baseline requires review'; END IF;
 definition:=replace(definition,old_fragment,$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$);
 EXECUTE definition;
END $discovery$;

CREATE OR REPLACE FUNCTION public.abandoned_draft_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT swiftpress_abandoned_draft_discovery.legacy_schedule_ready() OR EXISTS(
  SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c WHERE c.singleton AND c.lifecycle_enabled AND c.schedule_enabled
   AND c.eligibility_enabled AND c.deletion_enabled AND c.identity_mapping_ready AND c.writer_boundary_enabled AND c.writer_model_accepted
   AND (EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.eventual_policy AND q.state='review'
    AND q.blocked_reason IN ('eventual_pending','eventual_retry_pending','operational_complete','operational_review','eventual_identity_or_protection_review','executor_finality_unknown')
    AND q.next_attempt_at<=statement_timestamp())
    OR EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts a JOIN swiftpress_abandoned_drafts.executions e ON e.id=a.execution_id
     WHERE a.finished_at IS NULL AND e.lease_until<=statement_timestamp())))
$f$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.guard_retry_attempt(),
 swiftpress_abandoned_draft_discovery.retry_path_due(uuid),swiftpress_abandoned_draft_discovery.queue_retry(uuid,uuid,text,bigint)
 FROM PUBLIC,anon,authenticated,service_role;
-- Fence old one-shot workers; no legacy request is replayed under a new permit.
REVOKE EXECUTE ON FUNCTION public.claim_abandoned_operational_cleanup() FROM service_role;
REVOKE ALL ON FUNCTION public.claim_abandoned_operational_retry(),public.dispatch_abandoned_operational_retry(uuid,uuid,boolean),
 public.finish_abandoned_operational_retry(uuid,uuid,text,jsonb) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.claim_abandoned_operational_retry(),public.dispatch_abandoned_operational_retry(uuid,uuid,boolean),
 public.finish_abandoned_operational_retry(uuid,uuid,text,jsonb) TO service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_retry_members)
 UNION ALL (SELECT * FROM cp03a_retry_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR (SELECT to_jsonb(c) FROM swiftpress_abandoned_drafts.coordinator c) IS DISTINCT FROM (SELECT value FROM cp03a_retry_flags)
  OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid IN ('public.claim_abandoned_operational_retry()'::regprocedure,
   'public.dispatch_abandoned_operational_retry(uuid,uuid,boolean)'::regprocedure,'public.finish_abandoned_operational_retry(uuid,uuid,text,jsonb)'::regprocedure)
   AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef OR NOT ('search_path=pg_catalog'=ANY(p.proconfig))
    OR has_function_privilege('anon',p.oid,'EXECUTE') OR has_function_privilege('authenticated',p.oid,'EXECUTE')
    OR NOT has_function_privilege('service_role',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Eventual retry authority or activation changed'; END IF;
END $post$;
COMMIT;
