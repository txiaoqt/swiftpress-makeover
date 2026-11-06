-- Local-only continuation of 171000. Never relabel or replace a legacy manifest.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE orphan_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE orphan_schema ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
CREATE TEMP TABLE orphan_metadata ON COMMIT DROP AS SELECT oid,to_jsonb(p)-'prosrc' metadata FROM pg_proc p;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR to_regprocedure('public.prepare_automatic_file_cleanup()') IS NULL
 OR to_regprocedure('swiftpress_abandoned_draft_discovery.delete_was_dispatched(uuid)') IS NULL THEN
  RAISE EXCEPTION 'Orphan handoff requires accepted 171000 predecessor' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
-- Real handoff execution exposes the same injected-deadline record/SQL-alias
-- collision previously corrected only in orphan_due by 165300. Preserve the
-- predicate exactly and disambiguate its two SQL aliases; no eligibility change.
DO $deadline_alias$
DECLARE d text; anchor text:=$old$SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id WHERE w.attempt_id=p_attempt_id AND s.created_at+interval '24 hours'>statement_timestamp()$old$;
BEGIN
 d:=replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.operational_due(uuid)'::regprocedure),chr(13),'');
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'Operational deadline predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,anchor,$new$SELECT 1 FROM swiftpress_abandoned_drafts.writes guard_write JOIN public.order_submissions guard_submission ON guard_submission.id=guard_write.submission_id WHERE guard_write.attempt_id=p_attempt_id AND guard_submission.created_at+interval '24 hours'>statement_timestamp()$new$);
END $deadline_alias$;
CREATE UNIQUE INDEX cp03a_single_orphan_successor
 ON swiftpress_abandoned_drafts.cleanup_queue((manifest->>'handoff_source_queue'))
 WHERE eventual_policy AND manifest->>'source_type'='managed_handoff';

CREATE FUNCTION swiftpress_abandoned_draft_discovery.orphan_handoff_writer(p_queue uuid) RETURNS uuid
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE q record; root record; w record;
BEGIN
 SELECT * INTO q FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_queue;
 IF NOT FOUND OR q.manifest->>'source_type' IS DISTINCT FROM 'managed_handoff' THEN RETURN p_queue; END IF;
 SELECT * INTO root FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE file_id=(q.manifest->>'handoff_source_queue')::uuid;
 IF NOT FOUND OR root.eventual_policy OR root.resource_kind NOT IN ('orphan_original','orphan_preview')
  OR root.submission_id IS DISTINCT FROM q.submission_id OR root.state<>'review'
  OR root.blocked_reason IS DISTINCT FROM 'superseded_by_managed_orphan_handoff'
  OR root.manifest_digest IS DISTINCT FROM q.manifest->>'handoff_source_digest'
  OR root.file_id::text IS DISTINCT FROM q.manifest->>'writer_attempt_id'
  OR root.attempts<>0 OR root.execution_id IS NOT NULL OR root.claim_id IS NOT NULL
  OR swiftpress_abandoned_draft_discovery.delete_was_dispatched(root.file_id)
  OR NOT swiftpress_abandoned_drafts.managed_model_current(root.file_id) THEN RETURN NULL; END IF;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=root.file_id AND managed;
 IF NOT FOUND OR w.object_path IS DISTINCT FROM q.manifest->>'path'
  OR w.storage_object_id::text IS DISTINCT FROM q.manifest->>'object_id'
  OR w.storage_version IS DISTINCT FROM q.manifest->>'storage_version'
  OR root.manifest->'objects'->0->>'path' IS DISTINCT FROM w.object_path
  OR root.manifest->'objects'->0->>'object_id' IS DISTINCT FROM w.storage_object_id::text
  OR root.manifest->'objects'->0->>'storage_version' IS DISTINCT FROM w.storage_version THEN RETURN NULL; END IF;
 RETURN w.attempt_id;
END $f$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.orphan_handoff_writer(uuid) FROM PUBLIC,anon,authenticated,service_role;

CREATE FUNCTION swiftpress_abandoned_draft_discovery.handoff_legacy_orphan(p_attempt uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE root record; w record; obj record; sid uuid; successor uuid:=gen_random_uuid(); m jsonb; due timestamptz;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND lifecycle_enabled
  AND eligibility_enabled AND deletion_enabled AND identity_mapping_ready AND writer_boundary_enabled AND writer_model_accepted)
  OR NOT pg_try_advisory_xact_lock(hashtextextended('swiftpress:cp03a:executor',0)) THEN RETURN false; END IF;
 SELECT submission_id INTO sid FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_attempt;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=sid FOR UPDATE;
 SELECT * INTO root FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_attempt FOR UPDATE;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy
  AND manifest->>'source_type'='managed_handoff' AND manifest->>'handoff_source_queue'=p_attempt::text) THEN RETURN false; END IF;
 IF root.eventual_policy OR root.state<>'ready' OR root.resource_kind NOT IN ('orphan_original','orphan_preview')
  OR root.attempts<>0 OR root.execution_id IS NOT NULL OR root.claim_id IS NOT NULL OR root.finalized_at IS NOT NULL
  OR jsonb_array_length(root.manifest->'objects') IS DISTINCT FROM 1
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts WHERE attempt_id=p_attempt)
  OR swiftpress_abandoned_draft_discovery.delete_was_dispatched(p_attempt)
  OR EXISTS(SELECT 1 FROM swiftpress_historical_qa.files WHERE submission_id=sid) THEN RETURN false; END IF;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt AND managed;
 IF NOT FOUND OR w.submission_id IS DISTINCT FROM sid OR w.bucket IS DISTINCT FROM 'order-files'
  OR NOT swiftpress_abandoned_drafts.managed_model_current(p_attempt)
  OR root.resource_kind IS DISTINCT FROM (CASE WHEN w.writer='validator' THEN 'orphan_preview' ELSE 'orphan_original' END)
  OR root.manifest->'objects'->0->>'bucket' IS DISTINCT FROM w.bucket
  OR root.manifest->'objects'->0->>'path' IS DISTINCT FROM w.object_path
  OR root.manifest->'objects'->0->>'evidence_id' IS DISTINCT FROM p_attempt::text
  OR root.manifest->'objects'->0->>'object_id' IS DISTINCT FROM w.storage_object_id::text
  OR root.manifest->'objects'->0->>'storage_version' IS DISTINCT FROM w.storage_version THEN RETURN false; END IF;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[w.object_path]);
 due:=swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt);
 IF due IS NULL OR due>statement_timestamp() OR swiftpress_abandoned_drafts.orphan_due(p_attempt) IS NULL THEN RETURN false; END IF;
 SELECT id,version,metadata INTO obj FROM storage.objects WHERE bucket_id=w.bucket AND name=w.object_path
  AND id=w.storage_object_id AND version=w.storage_version AND metadata->>'size' ~ '^[0-9]+$';
 -- A missing catalogue row, NULL original identity or replacement authorizes nothing.
 IF NOT FOUND OR obj.id IS NULL OR obj.version IS NULL THEN RETURN false; END IF;
 m:=jsonb_build_object('policy','eventual_observation','source_type','managed_handoff','bucket',w.bucket,
  'path',w.object_path,'object_id',obj.id,'storage_version',obj.version,'bytes',(obj.metadata->>'size')::bigint,
  'attempt_id',successor,'writer_attempt_id',p_attempt,'submission_id',sid,'resource_kind',root.resource_kind,
  'handoff_source_queue',p_attempt,'handoff_source_digest',root.manifest_digest,
  'objects',jsonb_build_array(jsonb_build_object('bucket',w.bucket,'path',w.object_path,'object_id',obj.id,
   'storage_version',obj.version,'evidence_id',p_attempt)));
 UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=coalesce(registration_blocked_at,clock_timestamp())
  WHERE attempt_id=p_attempt;
 UPDATE swiftpress_abandoned_drafts.cleanup_queue SET state='review',blocked_reason='superseded_by_managed_orphan_handoff'
  WHERE file_id=p_attempt;
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,manifest_digest,
  resource_kind,eventual_policy,state,blocked_reason,next_attempt_at)
 VALUES(successor,sid,due,m,encode(sha256(convert_to(m::text,'UTF8')),'hex'),root.resource_kind,true,'review',
  'eventual_retry_pending',statement_timestamp()-interval '1 second');
 RETURN true;
END $f$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.handoff_legacy_orphan(uuid) FROM PUBLIC,anon,authenticated,service_role;

DO $compose$
DECLARE d text; anchor text;
BEGIN
 d:=replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.retry_path_due(uuid)'::regprocedure),chr(13),'');
 anchor:='WHERE rw.attempt_id=p_attempt AND rw.managed';
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'Orphan retry predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,anchor,'WHERE rw.attempt_id=swiftpress_abandoned_draft_discovery.orphan_handoff_writer(p_attempt) AND rw.managed');
 d:=replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.admit_receipt_orphan(uuid)'::regprocedure),chr(13),'');
 anchor:=' RETURN swiftpress_abandoned_draft_discovery.queue_retry(p_attempt,obj.id,obj.version,obj.bytes);';
 IF (length(d)-length(replace(d,anchor,'')))/length(anchor)<>1 THEN
  RAISE EXCEPTION 'Orphan admission predecessor mismatch' USING ERRCODE='55000'; END IF;
 EXECUTE replace(d,anchor,$insert$
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=p_attempt AND NOT eventual_policy) THEN
  RETURN swiftpress_abandoned_draft_discovery.handoff_legacy_orphan(p_attempt);
 END IF;
$insert$||anchor);
END $compose$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM orphan_members)
  UNION ALL (SELECT * FROM orphan_members EXCEPT SELECT * FROM pg_auth_members))
 OR EXISTS(SELECT 1 FROM orphan_schema s JOIN pg_namespace n USING(oid) WHERE n.nspacl IS DISTINCT FROM s.nspacl)
 OR EXISTS(SELECT 1 FROM orphan_metadata b JOIN pg_proc p USING(oid) WHERE b.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN
  RAISE EXCEPTION 'Orphan handoff changed protected authority metadata' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
