BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';

-- UNAPPLIED, SECURITY REVIEW REQUIRED. Depends on CP03A 140000, NOT CP03 130000.
-- No finality producer, activation, scheduler, role creation or physical deletion.
-- A successful upload/registration/expired URL can NEVER populate this queue.
-- New authority: exact Storage catalog identity SELECT for the existing owner,
-- service-only through RLS; two private FORCE-RLS tables; one service enqueue RPC.
CREATE TEMP TABLE cp03a_queue_memberships ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$
BEGIN
 IF current_user<>'postgres'
  OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_queue_memberships
   WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls
   AND NOT rolcreaterole AND NOT rolcreatedb AND NOT rolreplication)
  OR EXISTS(SELECT 1 FROM pg_catalog.pg_policy WHERE polrelid='storage.objects'::regclass AND NOT polpermissive)
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A queue authority requires review'; END IF;
 IF pg_catalog.pg_has_role('anon','swiftpress_function_owner','MEMBER')
  OR pg_catalog.pg_has_role('authenticated','swiftpress_function_owner','MEMBER')
  OR pg_catalog.pg_has_role('service_role','swiftpress_function_owner','MEMBER') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A application owner membership is prohibited'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE, INHERIT FALSE, SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT USAGE ON SCHEMA storage TO swiftpress_function_owner;
GRANT SELECT(id,bucket_id,name,version) ON storage.objects TO swiftpress_function_owner;
GRANT SELECT(submission_expires_at,fallback_expires_at) ON public.guest_sessions TO swiftpress_function_owner;
GRANT SELECT(status) ON public.file_analyses TO swiftpress_function_owner;
CREATE INDEX cp03a_guest_open_deadlines ON public.guest_sessions(submission_expires_at,id)
 WHERE status='open' AND sanitized_at IS NULL;
CREATE INDEX cp03a_guest_anchored_deadlines ON public.guest_sessions(fallback_expires_at,id)
 WHERE status='anchored' AND sanitized_at IS NULL;
CREATE INDEX cp03a_original_reference ON public.order_files(original_bucket,original_object_path);
CREATE INDEX cp03a_preview_reference ON public.order_files(preview_bucket,preview_object_path)
 WHERE preview_object_path IS NOT NULL;
CREATE POLICY cp03a_exact_storage_identity ON storage.objects FOR SELECT TO swiftpress_function_owner
 USING(public.swiftpress_is_service_role_request() AND bucket_id='order-files'
  AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
   WHERE w.bucket=objects.bucket_id AND w.object_path=objects.name));

SET LOCAL ROLE swiftpress_function_owner;
CREATE TABLE swiftpress_abandoned_drafts.executions (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 state text NOT NULL CHECK(state IN ('active','done','retry','review')),
 created_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 lease_until timestamptz NOT NULL,
 ended_at timestamptz,
 CHECK(lease_until>created_at),
 CHECK((state='active')=(ended_at IS NULL))
);
-- An expired/uncertain executor is NOT silently replaced. Review keeps this
-- exclusion occupied: lease expiry does not prove an HTTP operation has ended.
CREATE UNIQUE INDEX cp03a_single_executor ON swiftpress_abandoned_drafts.executions((true))
 WHERE state IN ('active','review');
CREATE TABLE swiftpress_abandoned_drafts.cleanup_queue (
 file_id uuid PRIMARY KEY,
 submission_id uuid NOT NULL REFERENCES public.order_submissions(id),
 due_at timestamptz NOT NULL,
 manifest jsonb NOT NULL CHECK(jsonb_typeof(manifest)='object'),
 manifest_digest text NOT NULL CHECK(manifest_digest~'^[0-9a-f]{64}$'),
 state text NOT NULL DEFAULT 'ready' CHECK(state IN ('ready','leased','retry','done','review')),
 attempts integer NOT NULL DEFAULT 0 CHECK(attempts BETWEEN 0 AND 3),
 next_attempt_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 execution_id uuid REFERENCES swiftpress_abandoned_drafts.executions(id),
 claim_id uuid,
 finalized_at timestamptz,
 blocked_reason text,
 CHECK((state='done')=(finalized_at IS NOT NULL)),
 CHECK((execution_id IS NULL)=(claim_id IS NULL)),
 CHECK(state<>'leased' OR execution_id IS NOT NULL)
);
CREATE INDEX cp03a_cleanup_ready ON swiftpress_abandoned_drafts.cleanup_queue(next_attempt_at,file_id)
 WHERE state IN ('ready','retry');
CREATE INDEX cp03a_cleanup_execution ON swiftpress_abandoned_drafts.cleanup_queue(execution_id,file_id);
CREATE INDEX cp03a_cleanup_submission ON swiftpress_abandoned_drafts.cleanup_queue(submission_id);
CREATE INDEX cp03a_retired_objects ON swiftpress_abandoned_drafts.cleanup_queue USING gin((manifest->'objects'));
CREATE INDEX cp03a_closed_file_writes ON swiftpress_abandoned_drafts.writes(logical_file_id,attempt_id)
 WHERE state='resolved';
CREATE INDEX cp03a_closed_write_discovery ON swiftpress_abandoned_drafts.writes(attempt_id)
 WHERE state='resolved' AND logical_file_id IS NOT NULL;
ALTER TABLE swiftpress_abandoned_drafts.coordinator ADD COLUMN last_write_attempt uuid;
ALTER TABLE swiftpress_abandoned_drafts.coordinator ADD COLUMN last_guest_deadline timestamptz,
 ADD COLUMN last_guest_session uuid,
 ADD CHECK((last_guest_deadline IS NULL)=(last_guest_session IS NULL));
ALTER TABLE swiftpress_abandoned_drafts.executions ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.executions FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.executions TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_drafts.cleanup_queue ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.cleanup_queue FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.cleanup_queue TO swiftpress_function_owner USING(true) WITH CHECK(true);

CREATE FUNCTION swiftpress_abandoned_drafts.immutable_manifest() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup tombstones are permanent'; END IF;
 IF (NEW.file_id,NEW.submission_id,NEW.due_at,NEW.manifest,NEW.manifest_digest)
  IS DISTINCT FROM (OLD.file_id,OLD.submission_id,OLD.due_at,OLD.manifest,OLD.manifest_digest) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup manifest is immutable'; END IF;
 IF OLD.state='done' AND NEW IS DISTINCT FROM OLD THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Finalized cleanup is immutable'; END IF;
 RETURN NEW;
END $f$;
CREATE TRIGGER cp03a_immutable_manifest BEFORE UPDATE OR DELETE ON swiftpress_abandoned_drafts.cleanup_queue
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_drafts.immutable_manifest();

CREATE FUNCTION swiftpress_abandoned_drafts.lock_object_references(p_paths text[]) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_path text;
BEGIN
 FOR v_path IN SELECT DISTINCT x FROM unnest(p_paths) x WHERE x IS NOT NULL ORDER BY x LOOP
  PERFORM pg_advisory_xact_lock(hashtextextended('swiftpress:cp03a:path:'||v_path,0));
 END LOOP;
END $f$;

-- This predicate is called ONLY in trusted service context under the same
-- submission row lock used by order/payment/analysis/admission guards.
-- All payments protect the draft, independent of attempt age or local status.
CREATE FUNCTION swiftpress_abandoned_drafts.cleanup_due(p_file_id uuid) RETURNS timestamptz
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v record; v_due timestamptz;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT f.id,f.submission_id,f.order_id,f.file_sequence,f.storage_scope,f.deleted_at,f.cleanup_claimed_at,
  f.original_bucket,f.original_object_path,f.preview_bucket,f.preview_object_path,
  s.customer_id,s.guest_session_id,s.order_type,s.status AS submission_status,
  s.configuration_locked_at INTO v FROM public.order_files f
  JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id;
 IF NOT FOUND THEN RETURN NULL; END IF;
 IF v.deleted_at IS NOT NULL OR v.cleanup_claimed_at IS NOT NULL OR v.order_id IS NOT NULL OR v.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v.submission_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v.submission_id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v.submission_id)
  OR EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=p_file_id AND status IN ('queued','processing'))
  OR public.has_unresolved_draft_writes(v.submission_id,p_file_id) THEN RETURN NULL; END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file
  CROSS JOIN LATERAL (VALUES(v.original_bucket,v.original_object_path),(v.preview_bucket,v.preview_object_path)) obj(bucket,path)
  WHERE other_file.id<>p_file_id AND obj.path IS NOT NULL AND
   ((other_file.original_bucket=obj.bucket AND other_file.original_object_path=obj.path)
    OR (other_file.preview_bucket=obj.bucket AND other_file.preview_object_path=obj.path))) THEN RETURN NULL; END IF;
 IF v.order_type='registered' AND v.submission_status='expired' AND v.guest_session_id IS NULL THEN
  SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
   WHERE submission_id=v.submission_id AND customer_id=v.customer_id AND abandoned_at IS NOT NULL;
  -- Exact legacy identity compatibility only. Per-attempt producer/consumer
  -- rollout is still blocked; no prefix-only ownership or guessed mapping.
  IF v.storage_scope IS DISTINCT FROM 'registered' OR v.original_bucket IS DISTINCT FROM 'order-files' OR v.original_object_path IS DISTINCT FROM
   'registered/'||v.customer_id::text||'/'||v.submission_id::text||'/'||v.file_sequence::text THEN RETURN NULL; END IF;
 ELSIF v.order_type='walk_in' THEN
  v_due:=swiftpress_abandoned_drafts.guest_due(p_file_id);
 ELSE RETURN NULL; END IF;
 IF v.preview_object_path IS NOT NULL AND (v.preview_bucket IS DISTINCT FROM 'order-files'
  OR v.preview_object_path IS DISTINCT FROM 'validation-previews/registered/'||v.submission_id::text||'/'||v.id::text||'.pdf')
 THEN RETURN NULL; END IF;
 IF v_due>statement_timestamp() THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

CREATE FUNCTION public.enqueue_abandoned_draft_file_cleanup(p_file_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v record; v_due timestamptz; v_manifest jsonb; v_objects jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_file_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact file identity required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND eligibility_enabled) THEN RETURN false; END IF;
 SELECT f.id,f.submission_id,f.file_sequence,f.original_bucket,f.original_object_path,
  f.preview_bucket,f.preview_object_path,s.customer_id,s.guest_session_id INTO v FROM public.order_files f
  JOIN public.order_submissions s ON s.id=f.submission_id WHERE f.id=p_file_id FOR UPDATE OF s SKIP LOCKED;
 IF NOT FOUND THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_file_id) THEN RETURN true; END IF;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[v.original_object_path,v.preview_object_path]);
 v_due:=swiftpress_abandoned_drafts.cleanup_due(p_file_id);
 IF v_due IS NULL THEN RETURN false; END IF;
 SELECT jsonb_agg(jsonb_build_object('bucket',x.bucket,'path',x.path,'object_id',o.id,'storage_version',o.version,
   'evidence_id',w.attempt_id,'roles',x.roles) ORDER BY x.ordinal) INTO v_objects
 FROM (VALUES(1,v.original_bucket,v.original_object_path,'["original","canonical"]'::jsonb),
  (2,v.preview_bucket,v.preview_object_path,'["preview"]'::jsonb)) x(ordinal,bucket,path,roles)
 JOIN swiftpress_abandoned_drafts.writes w ON w.submission_id=v.submission_id
  AND w.bucket=x.bucket AND w.object_path=x.path AND w.state='resolved'
  AND w.admission_closed_at IS NOT NULL AND w.finality_verified_at>=w.admission_closed_at
  AND length(btrim(w.finality_reference)) BETWEEN 1 AND 200
 LEFT JOIN storage.objects o ON o.bucket_id=x.bucket AND o.name=x.path
 WHERE x.path IS NOT NULL;
 IF v_objects IS NULL OR jsonb_array_length(v_objects)<>(1 + (v.preview_object_path IS NOT NULL)::integer)
 THEN RETURN false; END IF;
 v_manifest:=jsonb_build_object('file_id',v.id,'submission_id',v.submission_id,'order_id',NULL,
  'customer_id',v.customer_id,'guest_session_id',v.guest_session_id,'file_sequence',v.file_sequence,
  'due_at',v_due,'reason','terminal','cohort','new','historical_approval_digest',NULL,
  'writer_fence','closed','protection_check','clear','objects',v_objects);
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest)
 VALUES(v.id,v.submission_id,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'));
 RETURN true;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.execution_batch(p_execution_id uuid) RETURNS jsonb
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT jsonb_build_object('protocol',1,'execution_id',p_execution_id,'claims',coalesce(jsonb_agg(
  q.manifest||jsonb_build_object('claim_id',q.claim_id,'manifest_digest',q.manifest_digest,
   'database_now',statement_timestamp(),'lease_until',e.lease_until) ORDER BY q.file_id),'[]'::jsonb))
 FROM swiftpress_abandoned_drafts.cleanup_queue q JOIN swiftpress_abandoned_drafts.executions e ON e.id=q.execution_id
 WHERE e.id=p_execution_id AND e.state='active' AND q.state='leased'
 $f$;

CREATE OR REPLACE FUNCTION public.claim_abandoned_draft_file_cleanup(p_file_limit integer DEFAULT 10,
 p_object_limit integer DEFAULT 20,p_max_attempts integer DEFAULT 3) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v record; v_execution uuid:=gen_random_uuid(); v_count integer:=0; v_objects integer:=0; v_max integer;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_file_limit IS NULL OR p_file_limit NOT BETWEEN 1 AND 10 OR p_object_limit IS NULL
  OR p_object_limit NOT BETWEEN 1 AND 20 OR p_max_attempts IS NULL OR p_max_attempts NOT BETWEEN 1 AND 3 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid cleanup bounds'; END IF;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND deletion_enabled AND eligibility_enabled) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: Storage write finality not proven'; END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN
  RETURN jsonb_build_object('protocol',1,'execution_id',v_execution,'claims','[]'::jsonb); END IF;
 -- Never steal an expired executor. An unresolved request can outlive its lease.
 UPDATE swiftpress_abandoned_drafts.executions SET state='review',ended_at=clock_timestamp()
  WHERE state='active' AND lease_until<=clock_timestamp();
 UPDATE swiftpress_abandoned_drafts.cleanup_queue q SET state='review',blocked_reason='executor_finality_unknown'
  FROM swiftpress_abandoned_drafts.executions e WHERE e.id=q.execution_id AND e.state='review' AND q.state='leased';
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review')) THEN
  RETURN jsonb_build_object('protocol',1,'execution_id',v_execution,'claims','[]'::jsonb); END IF;
 SELECT least(max_attempts,p_max_attempts),least(file_limit,p_file_limit),least(object_limit,p_object_limit)
 INTO v_max,p_file_limit,p_object_limit FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
 INSERT INTO swiftpress_abandoned_drafts.executions(id,state,lease_until) VALUES(v_execution,'active',clock_timestamp()+interval '5 minutes');
 FOR v IN SELECT * FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE state IN ('ready','retry') AND next_attempt_at<=clock_timestamp() ORDER BY next_attempt_at,file_id LIMIT p_file_limit FOR UPDATE SKIP LOCKED
 LOOP
  PERFORM 1 FROM public.order_submissions WHERE id=v.submission_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE; END IF;
  IF v.attempts>=v_max OR swiftpress_abandoned_drafts.cleanup_due(v.file_id) IS DISTINCT FROM v.due_at THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='review',blocked_reason='eligibility_or_attempt_limit' WHERE file_id=v.file_id;
   CONTINUE;
  END IF;
  IF v_objects+jsonb_array_length(v.manifest->'objects')>p_object_limit THEN CONTINUE; END IF;
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='leased',execution_id=v_execution,
   claim_id=gen_random_uuid(),attempts=attempts+1 WHERE file_id=v.file_id;
  v_count:=v_count+1; v_objects:=v_objects+jsonb_array_length(v.manifest->'objects');
 END LOOP;
 IF v_count=0 THEN UPDATE swiftpress_abandoned_drafts.executions SET state='done',ended_at=clock_timestamp() WHERE id=v_execution; END IF;
 RETURN swiftpress_abandoned_drafts.execution_batch(v_execution);
END $f$;

CREATE OR REPLACE FUNCTION public.recheck_abandoned_draft_file_cleanup(p_execution_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v record; obj jsonb; actual uuid; actual_version text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_execution_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Execution identity required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND deletion_enabled AND eligibility_enabled)
  OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE id=p_execution_id AND state='active'
   AND lease_until>clock_timestamp()+interval '90 seconds') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: no authorized cleanup execution'; END IF;
 FOR v IN SELECT * FROM swiftpress_abandoned_drafts.cleanup_queue WHERE execution_id=p_execution_id AND state='leased' ORDER BY file_id FOR UPDATE
 LOOP
  PERFORM 1 FROM public.order_submissions WHERE id=v.submission_id FOR UPDATE;
  IF swiftpress_abandoned_drafts.cleanup_due(v.file_id) IS DISTINCT FROM v.due_at THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup protection changed'; END IF;
  FOR obj IN SELECT value FROM jsonb_array_elements(v.manifest->'objects') LOOP
   SELECT id,version INTO actual,actual_version FROM storage.objects WHERE bucket_id=obj->>'bucket' AND name=obj->>'path';
   -- Absence is permitted for idempotent retry, arrival/replacement is not.
   IF actual IS NOT NULL AND (actual IS DISTINCT FROM (obj->>'object_id')::uuid
    OR actual_version IS DISTINCT FROM obj->>'storage_version') THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup physical identity changed'; END IF;
   IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=(obj->>'evidence_id')::uuid
    AND submission_id=v.submission_id AND bucket=obj->>'bucket' AND object_path=obj->>'path'
    AND state='resolved' AND admission_closed_at IS NOT NULL AND finality_verified_at>=admission_closed_at
    AND length(btrim(finality_reference)) BETWEEN 1 AND 200) THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup writer proof changed'; END IF;
  END LOOP;
 END LOOP;
 RETURN swiftpress_abandoned_drafts.execution_batch(p_execution_id);
END $f$;

CREATE OR REPLACE FUNCTION public.finalize_abandoned_draft_file_cleanup(p_execution_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_execution_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Execution identity required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND deletion_enabled AND eligibility_enabled) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: physical absence and writer fence unproven'; END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN RETURN false; END IF;
 -- A done execution may merely be an empty claim. Without a trusted durable
 -- physical verification record it must not be returned as deletion success.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE id=p_execution_id AND state='done')
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions e JOIN swiftpress_abandoned_drafts.cleanup_queue q ON q.execution_id=e.id
   WHERE e.id=p_execution_id AND e.state='review' AND q.state='review' AND q.blocked_reason='physical_verification_unavailable') THEN RETURN false; END IF;
 PERFORM public.recheck_abandoned_draft_file_cleanup(p_execution_id);
 -- FAIL CLOSED: no trusted independent physical verifier is provisioned.
 -- Neither catalog absence, Storage info/HEAD metadata 404, application
 -- booleans nor a caller-supplied receipt can authorize completion. A future
 -- reviewed verifier must durably attest the exact execution_id, claim_id,
 -- manifest_digest, bucket/path, object_id AND storage_version, including
 -- deletion operation and independent backend-absence evidence. No producer,
 -- approval flag or success-receipt RPC is exposed by this preparation.
 -- Keep the existing immutable manifest and attempt identity as the durable
 -- blocked verification request; do not fabricate an evidence row.
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='review',blocked_reason='physical_verification_unavailable'
  WHERE execution_id=p_execution_id AND state='leased';
 UPDATE swiftpress_abandoned_drafts.executions SET state='review',ended_at=clock_timestamp() WHERE id=p_execution_id;
 RETURN false;
END $f$;

CREATE OR REPLACE FUNCTION public.retry_abandoned_draft_file_cleanup(p_execution_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v record; v_max integer;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_execution_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Execution identity required'; END IF;
 IF NOT pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN RETURN false; END IF;
 SELECT * INTO v FROM swiftpress_abandoned_drafts.executions WHERE id=p_execution_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A blocked: no authorized cleanup execution'; END IF;
 IF v.state IN ('retry','done') THEN RETURN true; END IF;
 IF v.state='review' THEN RETURN false; END IF;
 SELECT max_attempts INTO v_max FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
 IF v.lease_until<=clock_timestamp() THEN
  UPDATE swiftpress_abandoned_drafts.executions SET state='review',ended_at=clock_timestamp() WHERE id=p_execution_id;
  UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='review',blocked_reason='executor_finality_unknown'
   WHERE execution_id=p_execution_id AND state='leased';
  RETURN false;
 END IF;
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state=CASE WHEN attempts>=v_max THEN 'review' ELSE 'retry' END,
  blocked_reason=CASE WHEN attempts>=v_max THEN 'attempt_limit' ELSE NULL END,
  next_attempt_at=clock_timestamp()+interval '15 minutes'
  WHERE execution_id=p_execution_id AND state='leased';
 UPDATE swiftpress_abandoned_drafts.executions SET state='retry',ended_at=clock_timestamp() WHERE id=p_execution_id;
 RETURN true;
END $f$;

-- Permanently fence identities once an exact abandoned manifest is recorded.
-- This is a DB fence, NOT revocation of an already issued Storage capability.
CREATE FUNCTION public.cp03a_guard_cleanup_tombstone() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_id uuid; v_old uuid;
BEGIN
 IF TG_TABLE_NAME='file_analyses' THEN
  SELECT submission_id INTO v_id FROM public.order_files WHERE id=NEW.file_id;
  IF TG_OP='UPDATE' THEN SELECT submission_id INTO v_old FROM public.order_files WHERE id=OLD.file_id; END IF;
 ELSIF TG_TABLE_NAME='file_page_analyses' THEN
  SELECT f.submission_id INTO v_id FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=NEW.file_analysis_id;
  IF TG_OP='UPDATE' THEN SELECT f.submission_id INTO v_old FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE a.id=OLD.file_analysis_id; END IF;
 ELSIF TG_TABLE_NAME='order_submissions' THEN v_id:=NEW.id;
 ELSIF TG_OP='DELETE' THEN v_id:=OLD.submission_id;
 ELSE v_id:=NEW.submission_id; IF TG_OP='UPDATE' THEN v_old:=OLD.submission_id; END IF;
 END IF;
 PERFORM 1 FROM public.order_submissions WHERE id IN (v_id,v_old) ORDER BY id FOR UPDATE;
 -- Same ordering as enqueue: submission, then sorted physical identities.
 -- Serialize references in OTHER submissions too; a snapshot-only absence
 -- test could otherwise race a newly inserted cross-submission reference.
 IF TG_TABLE_NAME='order_files' THEN
  IF TG_OP='UPDATE' THEN
   PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[NEW.original_object_path,NEW.preview_object_path,OLD.original_object_path,OLD.preview_object_path]);
  ELSIF TG_OP='INSERT' THEN
   PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[NEW.original_object_path,NEW.preview_object_path]);
  ELSE PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[OLD.original_object_path,OLD.preview_object_path]); END IF;
  IF TG_OP<>'DELETE' THEN
   IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE
    (manifest->'objects') @> jsonb_build_array(jsonb_build_object('bucket',NEW.original_bucket,'path',NEW.original_object_path))
    OR (NEW.preview_object_path IS NOT NULL AND (manifest->'objects') @>
     jsonb_build_array(jsonb_build_object('bucket',NEW.preview_bucket,'path',NEW.preview_object_path)))) THEN
    RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Retired physical identity cannot be referenced'; END IF;
  END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE submission_id IN (v_id,v_old)) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Abandoned cleanup identity permanently retired'; END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF;
 RETURN NEW;
END $f$;

-- Keep the accepted Registered deadline implementation; compose it rather
-- than copying/replacing the approved session lifecycle and financial guards.
ALTER FUNCTION public.coordinate_abandoned_draft_cleanup(integer,integer) SET SCHEMA swiftpress_abandoned_drafts;
ALTER FUNCTION swiftpress_abandoned_drafts.coordinate_abandoned_draft_cleanup(integer,integer) RENAME TO coordinate_registered_deadlines;
CREATE FUNCTION public.coordinate_abandoned_draft_cleanup(p_session_limit integer DEFAULT 10,p_file_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v record; v_cursor uuid; v_count integer:=0; v_guest_count integer:=0;
 v_guest_deadline timestamptz; v_guest_session uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_session_limit IS NULL OR p_session_limit NOT BETWEEN 1 AND 10
  OR p_file_limit IS NULL OR p_file_limit NOT BETWEEN 1 AND 10 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid coordinator bounds'; END IF;
 -- Serialize all discovery, including Guest expiration, before any mutation.
 PERFORM 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton FOR UPDATE SKIP LOCKED;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled) THEN
  RETURN jsonb_build_object('protocol',1,'ready',false); END IF;
 PERFORM swiftpress_abandoned_drafts.coordinate_registered_deadlines(p_session_limit,p_file_limit);
 SELECT last_guest_deadline,last_guest_session INTO v_guest_deadline,v_guest_session
  FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
 -- Two indexed deadline probes, at most ten Guest sessions total. Never call
 -- the historical unbounded terminate_expired_guest_sessions() batch.
 FOR v IN SELECT g.id,g.status,d.due FROM public.guest_sessions g JOIN (
  SELECT id,due FROM (
   (SELECT id,submission_expires_at AS due FROM public.guest_sessions WHERE status='open'
     AND sanitized_at IS NULL AND submission_expires_at<=statement_timestamp()
     AND (v_guest_deadline IS NULL OR (submission_expires_at,id)>(v_guest_deadline,v_guest_session))
     ORDER BY submission_expires_at,id LIMIT p_session_limit)
   UNION ALL
   (SELECT id,fallback_expires_at AS due FROM public.guest_sessions WHERE status='anchored'
     AND sanitized_at IS NULL AND fallback_expires_at<=statement_timestamp()
     AND (v_guest_deadline IS NULL OR (fallback_expires_at,id)>(v_guest_deadline,v_guest_session))
     ORDER BY fallback_expires_at,id LIMIT p_session_limit)
  ) deadlines ORDER BY due,id LIMIT p_session_limit) d ON d.id=g.id ORDER BY d.due,g.id FOR UPDATE OF g SKIP LOCKED
 LOOP
  UPDATE swiftpress_abandoned_drafts.coordinator SET last_guest_deadline=v.due,last_guest_session=v.id WHERE singleton;
  v_guest_count:=v_guest_count+1;
  -- Sanitization of a legitimate order's session is not abandonment. Leave
  -- those sessions to their existing workflow, with no cleanup classification.
  IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.guest_session_id=v.id
   AND (s.configuration_locked_at IS NOT NULL OR s.status<>'draft'
    OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
    OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id))) THEN CONTINUE; END IF;
  PERFORM public.sanitize_guest_session(v.id,CASE WHEN v.status='open'
   THEN 'submission_timeout'::public.guest_session_termination_reason ELSE 'fallback_timeout'::public.guest_session_termination_reason END);
 END LOOP;
 IF v_guest_count=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator
  SET last_guest_deadline=NULL,last_guest_session=NULL WHERE singleton; END IF;
 -- Recover a crashed executor into REVIEW, even though readiness correctly
 -- refuses another claim while that executor still occupies the exclusion.
 IF pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN
  UPDATE swiftpress_abandoned_drafts.executions SET state='review',ended_at=clock_timestamp()
   WHERE state='active' AND lease_until<=clock_timestamp();
  UPDATE swiftpress_abandoned_drafts.cleanup_queue q SET state='review',blocked_reason='executor_finality_unknown'
   FROM swiftpress_abandoned_drafts.executions e WHERE e.id=q.execution_id AND e.state='review' AND q.state='leased';
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND eligibility_enabled) THEN
  SELECT last_write_attempt INTO v_cursor FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
  FOR v IN SELECT attempt_id,logical_file_id FROM swiftpress_abandoned_drafts.writes WHERE state='resolved'
   AND logical_file_id IS NOT NULL AND (v_cursor IS NULL OR attempt_id>v_cursor)
   ORDER BY attempt_id LIMIT p_file_limit
  LOOP
   PERFORM public.enqueue_abandoned_draft_file_cleanup(v.logical_file_id);
   UPDATE swiftpress_abandoned_drafts.coordinator SET last_write_attempt=v.attempt_id WHERE singleton;
   v_count:=v_count+1;
  END LOOP;
  IF v_count=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator SET last_write_attempt=NULL WHERE singleton; END IF;
 END IF;
 RETURN jsonb_build_object('protocol',1,'ready',EXISTS(
  SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c WHERE c.singleton AND c.eligibility_enabled AND c.deletion_enabled
   AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review'))
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=clock_timestamp())));
END $f$;

CREATE OR REPLACE FUNCTION public.abandoned_draft_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE c.singleton AND c.schedule_enabled AND c.lifecycle_enabled AND (
   EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='open' AND sanitized_at IS NULL AND submission_expires_at<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE status='anchored' AND sanitized_at IS NULL AND fallback_expires_at<=statement_timestamp())
   OR (c.eligibility_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE state='resolved' AND logical_file_id IS NOT NULL))
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active' AND lease_until<=statement_timestamp())
   OR (c.deletion_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp()))))
 $f$;

REVOKE ALL ON ALL TABLES IN SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.enqueue_abandoned_draft_file_cleanup(uuid),public.cp03a_guard_cleanup_tombstone(),
 public.coordinate_abandoned_draft_cleanup(integer,integer)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.enqueue_abandoned_draft_file_cleanup(uuid),public.coordinate_abandoned_draft_cleanup(integer,integer) TO service_role;
GRANT EXECUTE ON FUNCTION public.cp03a_guard_cleanup_tombstone() TO postgres;
RESET ROLE;
CREATE TRIGGER cp03a_retired_submission BEFORE UPDATE ON public.order_submissions FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_cleanup_tombstone();
CREATE TRIGGER cp03a_retired_order BEFORE INSERT OR UPDATE OF submission_id ON public.orders FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_cleanup_tombstone();
CREATE TRIGGER cp03a_retired_payment BEFORE INSERT OR UPDATE OF submission_id ON public.payments FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_cleanup_tombstone();
CREATE TRIGGER cp03a_retired_file BEFORE INSERT OR UPDATE OR DELETE ON public.order_files FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_cleanup_tombstone();
CREATE TRIGGER cp03a_retired_analysis BEFORE INSERT OR UPDATE ON public.file_analyses FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_cleanup_tombstone();
CREATE TRIGGER cp03a_retired_page BEFORE INSERT OR UPDATE ON public.file_page_analyses FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_cleanup_tombstone();
SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.cp03a_guard_cleanup_tombstone() FROM postgres;
DO $disabled$
BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled OR schedule_enabled) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A queue must install disabled'; END IF;
END $disabled$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$
BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_queue_memberships)
 UNION ALL (SELECT * FROM cp03a_queue_memberships EXCEPT
  SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
   WHERE roleid='swiftpress_function_owner'::regrole))
 OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR pg_catalog.has_schema_privilege('anon','swiftpress_abandoned_drafts','USAGE')
 OR pg_catalog.has_schema_privilege('authenticated','swiftpress_abandoned_drafts','USAGE')
 OR pg_catalog.has_schema_privilege('service_role','swiftpress_abandoned_drafts','USAGE') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A queue security postcondition failed'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE (n.nspname='swiftpress_abandoned_drafts' OR (n.nspname='public' AND p.proname IN
   ('enqueue_abandoned_draft_file_cleanup','cp03a_guard_cleanup_tombstone','coordinate_abandoned_draft_cleanup',
    'claim_abandoned_draft_file_cleanup','recheck_abandoned_draft_file_cleanup',
    'finalize_abandoned_draft_file_cleanup','retry_abandoned_draft_file_cleanup','abandoned_draft_schedule_ready')))
   AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
    OR NOT('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
    OR pg_catalog.has_function_privilege('anon',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A queue function security failed'; END IF;
END $post$;
COMMIT;
