BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED. Complete exact orphan-attempt manifests; no scans of Storage.
-- Orphans remain protected until positively resolved by the accepted writer
-- model. No timeout, registration absence or Storage absence resolves a writer.
CREATE TEMP TABLE cp03a_orphan_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_orphan_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Orphan installation authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
ALTER TABLE swiftpress_abandoned_drafts.cleanup_queue ADD COLUMN resource_kind text NOT NULL DEFAULT 'file'
 CHECK(resource_kind IN ('file','orphan_original','orphan_preview')),
 ADD CHECK(coalesce(manifest->>'resource_kind','file')=resource_kind);
CREATE INDEX cp03a_all_resolved_attempts ON swiftpress_abandoned_drafts.writes(attempt_id) WHERE state='resolved';

CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.cleanup_file_due(p_file_id uuid) RETURNS timestamptz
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
  -- The namespace check complements the exact ledger and insertion provenance
  -- guard. Prefix matching alone never establishes ownership or finality.
  IF v.storage_scope IS DISTINCT FROM 'registered' OR v.original_bucket IS DISTINCT FROM 'order-files' OR NOT public.cp03a_file_path_matches(v.original_object_path,
   'registered/'||v.customer_id::text||'/'||v.submission_id::text||'/'||v.file_sequence::text) THEN RETURN NULL; END IF;
 ELSIF v.order_type='walk_in' THEN
  v_due:=swiftpress_abandoned_drafts.guest_due(p_file_id);
 ELSE RETURN NULL; END IF;
 IF v.preview_object_path IS NOT NULL AND (v.preview_bucket IS DISTINCT FROM 'order-files'
  OR NOT public.cp03a_file_path_matches(v.preview_object_path,'validation-previews/registered/'||v.submission_id::text||'/'||v.id::text||'.pdf'))
 THEN RETURN NULL; END IF;
 IF v_due>statement_timestamp() THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.orphan_due(p_attempt_id uuid) RETURNS timestamptz
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE w record; s record; v_due timestamptz; v_legacy text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed AND state='resolved'
  AND writer_phase='storage_accepted' AND admission_closed_at IS NOT NULL AND finality_verified_at>=admission_closed_at
  AND writer_closed_at IS NOT NULL AND capability_resolved_at IS NOT NULL AND finality_reference IS NOT NULL;
 IF NOT FOUND OR NOT swiftpress_abandoned_drafts.managed_model_current(p_attempt_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE id=p_attempt_id) THEN RETURN NULL; END IF;
 SELECT id,customer_id,guest_session_id,order_type,status,configuration_locked_at INTO s FROM public.order_submissions WHERE id=w.submission_id;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE (original_bucket=w.bucket AND original_object_path=w.object_path)
   OR (preview_bucket=w.bucket AND preview_object_path=w.object_path))
  OR EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=w.logical_file_id AND status IN ('queued','processing')) THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.status='expired' AND s.guest_session_id IS NULL THEN
  SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=s.id AND abandoned_at IS NOT NULL AND customer_id=s.customer_id;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL THEN
  SELECT greatest(g.sanitized_at+interval '24 hours',coalesce(f.retention_delete_at,g.sanitized_at+interval '24 hours')) INTO v_due
   FROM public.guest_sessions g LEFT JOIN public.order_files f ON f.id=w.logical_file_id AND f.submission_id=s.id
   WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF w.writer='validator' AND w.logical_file_id IS NOT NULL THEN
  v_legacy:='validation-previews/registered/'||s.id::text||'/'||w.logical_file_id::text||'.pdf';
 ELSIF w.writer='registered_direct' AND s.order_type='registered' THEN
  v_legacy:='registered/'||s.customer_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text;
 ELSIF w.writer='guest_signed' AND s.order_type='walk_in' THEN
  v_legacy:='walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text;
 ELSE RETURN NULL; END IF;
 IF NOT public.cp03a_file_path_matches(w.object_path,v_legacy) OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.cleanup_due(p_file_id uuid) RETURNS timestamptz
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF EXISTS(SELECT 1 FROM public.order_files WHERE id=p_file_id) THEN
  RETURN swiftpress_abandoned_drafts.cleanup_file_due(p_file_id); END IF;
 RETURN swiftpress_abandoned_drafts.orphan_due(p_file_id);
END $f$;

CREATE FUNCTION public.enqueue_abandoned_draft_orphan_cleanup(p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE w record; s record; v_due timestamptz; v_kind text; v_file uuid; v_manifest jsonb; v_object uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_attempt_id IS NULL THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact attempt identity required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND eligibility_enabled) THEN RETURN false; END IF;
 SELECT submission_id INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=w.submission_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[w.object_path]);
 v_due:=swiftpress_abandoned_drafts.orphan_due(p_attempt_id);
 IF v_due IS NULL THEN RETURN false; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_attempt_id) THEN RETURN true; END IF;
 SELECT customer_id,guest_session_id INTO s FROM public.order_submissions WHERE id=w.submission_id;
 v_kind:=CASE WHEN w.writer='validator' THEN 'orphan_preview' ELSE 'orphan_original' END;
 v_file:=CASE WHEN w.writer='validator' THEN w.logical_file_id ELSE w.attempt_id END;
 SELECT id INTO v_object FROM storage.objects WHERE bucket_id=w.bucket AND name=w.object_path;
 IF v_object IS NOT NULL AND v_object IS DISTINCT FROM w.storage_object_id THEN RETURN false; END IF;
 v_manifest:=jsonb_build_object('file_id',v_file,'submission_id',w.submission_id,'order_id',NULL,
  'customer_id',s.customer_id,'guest_session_id',s.guest_session_id,'file_sequence',w.logical_file_sequence,
  'due_at',v_due,'reason','terminal','cohort','new','historical_approval_digest',NULL,
  'writer_fence','closed','protection_check','clear','resource_kind',v_kind,
  'objects',jsonb_build_array(jsonb_build_object('bucket',w.bucket,'path',w.object_path,'object_id',v_object,
   'storage_version',w.storage_version,'evidence_id',w.attempt_id,'roles',CASE WHEN w.writer='validator' THEN '["preview"]'::jsonb ELSE '["original"]'::jsonb END)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,resource_kind)
 VALUES(w.attempt_id,w.submission_id,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),v_kind);
 RETURN true;
END $f$;

CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.immutable_manifest() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 IF TG_OP='DELETE' THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup tombstones are permanent'; END IF;
 IF (NEW.file_id,NEW.submission_id,NEW.due_at,NEW.manifest,NEW.manifest_digest,NEW.resource_kind)
  IS DISTINCT FROM (OLD.file_id,OLD.submission_id,OLD.due_at,OLD.manifest,OLD.manifest_digest,OLD.resource_kind) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup manifest is immutable'; END IF;
 IF OLD.state='done' AND NEW IS DISTINCT FROM OLD THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Finalized cleanup is immutable'; END IF;
 RETURN NEW;
END $f$;

CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.coordinate_registered_deadlines(p_session_limit integer DEFAULT 10,p_file_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog
 SET statement_timeout='5s' AS $f$
DECLARE v_row record; v_cursor record; v_count integer:=0; v_now timestamptz:=clock_timestamp();
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_session_limit IS NULL OR p_session_limit NOT BETWEEN 1 AND 10
  OR p_file_limit IS NULL OR p_file_limit NOT BETWEEN 1 AND 10 THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid coordinator bounds'; END IF;
 SELECT last_deadline,last_submission,lifecycle_enabled INTO v_cursor FROM swiftpress_abandoned_drafts.coordinator
  WHERE singleton FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN jsonb_build_object('protocol',1,'ready',false); END IF;
 IF NOT v_cursor.lifecycle_enabled THEN RETURN jsonb_build_object('protocol',1,'ready',false); END IF;
 -- Persist a bounded keyset even across protected records. Otherwise an old
 -- protected payment could permanently starve every later expired session.
 -- Lock submission BEFORE private session, matching join/logout/order guards.
 FOR v_row IN SELECT submission_id,disconnect_after FROM swiftpress_abandoned_drafts.sessions
  WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=v_now
   AND (disconnect_after,submission_id)>(coalesce(v_cursor.last_deadline,'-infinity'::timestamptz),coalesce(v_cursor.last_submission,'00000000-0000-0000-0000-000000000000'::uuid))
  ORDER BY disconnect_after,submission_id LIMIT p_session_limit
 LOOP
  PERFORM swiftpress_abandoned_drafts.abandon(v_row.submission_id,'disconnected');
  UPDATE swiftpress_abandoned_drafts.coordinator
   SET last_deadline=v_row.disconnect_after,last_submission=v_row.submission_id WHERE singleton;
  v_count:=v_count+1;
 END LOOP;
 IF v_count=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator
  SET last_deadline=NULL,last_submission=NULL WHERE singleton; END IF;
 -- No claim or Storage invocation is authorized while writer proof is missing.
 RETURN jsonb_build_object('protocol',1,'ready',false);
END $f$;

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
  WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp() ORDER BY next_attempt_at,file_id LIMIT p_file_limit FOR UPDATE SKIP LOCKED
 LOOP
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue claimed WHERE claimed.execution_id=v_execution
   AND claimed.state='leased' AND claimed.submission_id=v.submission_id
   AND claimed.manifest->>'file_sequence'=v.manifest->>'file_sequence') THEN CONTINUE; END IF;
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
CREATE OR REPLACE FUNCTION public.coordinate_abandoned_draft_cleanup(p_session_limit integer DEFAULT 10,p_file_limit integer DEFAULT 10)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v record; v_capability_cursor uuid; v_capabilities integer:=0; v_receipt_cursor uuid; v_receipts integer:=0; v_cursor uuid; v_count integer:=0; v_guest_count integer:=0;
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
     AND (submission_expires_at,id)>(coalesce(v_guest_deadline,'-infinity'::timestamptz),coalesce(v_guest_session,'00000000-0000-0000-0000-000000000000'::uuid))
     ORDER BY submission_expires_at,id LIMIT p_session_limit)
   UNION ALL
   (SELECT id,fallback_expires_at AS due FROM public.guest_sessions WHERE status='anchored'
     AND sanitized_at IS NULL AND fallback_expires_at<=statement_timestamp()
     AND (fallback_expires_at,id)>(coalesce(v_guest_deadline,'-infinity'::timestamptz),coalesce(v_guest_session,'00000000-0000-0000-0000-000000000000'::uuid))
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
 SELECT last_capability_attempt INTO v_capability_cursor FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
 FOR v IN SELECT attempt_id FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('prepared','receiving') AND state='uncertain'
  AND attempt_id>coalesce(v_capability_cursor,'00000000-0000-0000-0000-000000000000'::uuid) ORDER BY attempt_id LIMIT p_file_limit
 LOOP
  PERFORM swiftpress_abandoned_drafts.close_unused_managed_capability(v.attempt_id);
  UPDATE swiftpress_abandoned_drafts.coordinator SET last_capability_attempt=v.attempt_id WHERE singleton;
  v_capabilities:=v_capabilities+1;
 END LOOP;
 IF v_capabilities=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator SET last_capability_attempt=NULL WHERE singleton; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND writer_model_accepted AND identity_mapping_ready) THEN
  SELECT last_receipt_attempt INTO v_receipt_cursor FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
  FOR v IN SELECT attempt_id FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain'
   AND attempt_id>coalesce(v_receipt_cursor,'00000000-0000-0000-0000-000000000000'::uuid) ORDER BY attempt_id LIMIT p_file_limit
  LOOP
   PERFORM swiftpress_abandoned_drafts.settle_managed_write(v.attempt_id);
   UPDATE swiftpress_abandoned_drafts.coordinator SET last_receipt_attempt=v.attempt_id WHERE singleton;
   v_receipts:=v_receipts+1;
  END LOOP;
  IF v_receipts=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator SET last_receipt_attempt=NULL WHERE singleton; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND eligibility_enabled) THEN
  SELECT last_write_attempt INTO v_cursor FROM swiftpress_abandoned_drafts.coordinator WHERE singleton;
  FOR v IN SELECT attempt_id,logical_file_id FROM swiftpress_abandoned_drafts.writes WHERE state='resolved'
   AND attempt_id>coalesce(v_cursor,'00000000-0000-0000-0000-000000000000'::uuid)
   ORDER BY attempt_id LIMIT p_file_limit
  LOOP
   IF v.logical_file_id IS NOT NULL THEN PERFORM public.enqueue_abandoned_draft_file_cleanup(v.logical_file_id); END IF;
   PERFORM public.enqueue_abandoned_draft_orphan_cleanup(v.attempt_id);
   UPDATE swiftpress_abandoned_drafts.coordinator SET last_write_attempt=v.attempt_id WHERE singleton;
   v_count:=v_count+1;
  END LOOP;
  IF v_count=0 THEN UPDATE swiftpress_abandoned_drafts.coordinator SET last_write_attempt=NULL WHERE singleton; END IF;
 END IF;
 RETURN jsonb_build_object('protocol',1,'ready',EXISTS(
  SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c WHERE c.singleton AND c.eligibility_enabled AND c.deletion_enabled
   AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review'))
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp())));
END $f$;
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
   OR (c.deletion_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp()))))
 $f$;

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.enqueue_abandoned_draft_orphan_cleanup(uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.enqueue_abandoned_draft_orphan_cleanup(uuid) TO service_role;
DO $disabled$ BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled
  OR deletion_enabled OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Orphan preparation must install disabled'; END IF;
END $disabled$;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_orphan_members)
 UNION ALL (SELECT * FROM cp03a_orphan_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_catalog.pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role')
  AND pg_catalog.has_schema_privilege(r.oid,'swiftpress_abandoned_drafts','USAGE')) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Orphan security postcondition failed'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE (n.nspname='swiftpress_abandoned_drafts' OR (n.nspname='public' AND p.proname IN
   ('enqueue_abandoned_draft_orphan_cleanup','coordinate_abandoned_draft_cleanup','abandoned_draft_schedule_ready',
    'claim_abandoned_draft_file_cleanup','recheck_abandoned_draft_file_cleanup',
    'finalize_abandoned_draft_file_cleanup','retry_abandoned_draft_file_cleanup')))
   AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
    OR NOT('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
    OR pg_catalog.has_function_privilege('anon',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Orphan function security failed'; END IF;
END $post$;
COMMIT;
