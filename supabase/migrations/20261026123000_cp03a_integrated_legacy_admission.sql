BEGIN;
SET LOCAL lock_timeout = '3s';
SET LOCAL statement_timeout = '30s';
CREATE TEMP TABLE cp03a_recovery_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user <> 'postgres'
  OR EXISTS(SELECT 1 FROM cp03a_recovery_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR NOT EXISTS(SELECT 1 FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()'::regprocedure)
 THEN RAISE EXCEPTION 'CP03A recovery baseline mismatch'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

-- LEGACY only: durable ledger ownership + terminal state + current exact Storage identity
-- + post-deadline catalog observation. No synthesized managed writer receipts.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.legacy_file_proven_due(p_file uuid,p_path text)
RETURNS timestamptz LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE f record; s record; due timestamptz;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT id,submission_id,order_id,deleted_at,cleanup_claimed_at,storage_scope,file_sequence,
  original_bucket,original_object_path,preview_object_path,size_bytes,retention_delete_at,created_at
 INTO f FROM public.order_files WHERE id=p_file AND original_bucket='order-files'
 AND original_object_path=p_path;
 IF NOT FOUND OR f.order_id IS NOT NULL OR f.deleted_at IS NOT NULL
 OR f.cleanup_claimed_at IS NOT NULL OR f.preview_object_path IS NOT NULL OR f.size_bytes IS NULL
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
    WHERE w.submission_id=f.submission_id)
 OR EXISTS(SELECT 1 FROM public.order_files other_file
    WHERE other_file.id<>f.id AND
       ((other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
        OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path)))
 THEN RETURN NULL; END IF;
 SELECT id,order_type,status,customer_id,guest_session_id,configuration_locked_at INTO s
 FROM public.order_submissions WHERE id=f.submission_id;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
 OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
 OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
 OR EXISTS(SELECT 1 FROM public.order_files ofile WHERE ofile.submission_id=s.id AND ofile.order_id IS NOT NULL)
 OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files af ON af.id=a.file_id
    WHERE af.submission_id=s.id AND a.status IN ('queued','processing'))
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
    WHERE submission_id=s.id AND expires_at>statement_timestamp())
 THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.status='expired' AND s.guest_session_id IS NULL
    AND f.storage_scope='registered' AND
    public.cp03a_file_path_matches(p_path,
      'registered/'||s.customer_id::text||'/'||s.id::text||'/'||f.file_sequence::text)
 THEN
  SELECT abandoned_at INTO due FROM swiftpress_abandoned_drafts.sessions
  WHERE submission_id=s.id AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.status='draft' AND s.customer_id IS NULL
    AND f.storage_scope='walk_in_temporary'
    AND public.cp03a_file_path_matches(p_path,
      'walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||f.file_sequence::text)
 THEN
  due:=swiftpress_abandoned_drafts.guest_due(f.id);
 ELSE RETURN NULL; END IF;
 IF due IS NULL OR due>statement_timestamp() OR f.created_at>due
   OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
   OR NOT EXISTS(
    SELECT 1 FROM storage.objects o
    JOIN swiftpress_abandoned_draft_discovery.discovered_objects d ON d.path=o.name
    JOIN swiftpress_abandoned_draft_discovery.daily_scan scan ON scan.singleton
    WHERE o.bucket_id='order-files' AND o.name=p_path
     AND o.id=d.object_id AND o.version IS NOT NULL AND o.version=d.storage_version
     AND d.last_present AND d.last_run=scan.run_id AND d.last_seen_at>=due+interval '15 minutes'
     AND d.bytes=f.size_bytes AND o.metadata->>'size'=f.size_bytes::text)
 THEN RETURN NULL; END IF;
 RETURN due;
END $f$;

-- Re-validate exact legacy identity on every new generation. The managed-write
-- guard remains authoritative unless independent LEGACY proof above succeeds.
DO $patch_due$
DECLARE d text;
BEGIN
 d:=replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.legacy_path_due(text)'::regprocedure),chr(13),'');
 IF position('OR public.has_unresolved_draft_writes(v_sub,f.id)' in d)=0
 OR position('v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);' in d)=0
 THEN RAISE EXCEPTION 'Legacy path due baseline mismatch'; END IF;
 d:=replace(d,
  'OR public.has_unresolved_draft_writes(v_sub,f.id)',
  'OR (public.has_unresolved_draft_writes(v_sub,f.id) AND swiftpress_abandoned_draft_discovery.legacy_file_proven_due(f.id,p_path) IS NULL)');
 d:=replace(d,
  'v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);',
  'v_due:=coalesce(swiftpress_abandoned_drafts.cleanup_file_due(f.id), swiftpress_abandoned_draft_discovery.legacy_file_proven_due(f.id,p_path));');
 EXECUTE d;
END $patch_due$;

-- A single locked submission and queue row, plus exact object-reference locks,
-- already establish serialization; row-locking order_files additionally hides
-- registered rows from this deliberately restricted UPDATE role.
DO $bridge$
DECLARE d text;
BEGIN
 d:=replace(pg_get_functiondef('swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()'::regprocedure),chr(13),'');
 IF position('WHERE id=q.file_id AND submission_id=q.submission_id FOR UPDATE;' in d)=0
 OR position('swiftpress_abandoned_drafts.cleanup_file_due(f.id) IS DISTINCT FROM q.due_at' in d)=0
 THEN RAISE EXCEPTION 'Queue bridge baseline mismatch'; END IF;
 d:=replace(d,'WHERE id=q.file_id AND submission_id=q.submission_id FOR UPDATE;',
 'WHERE id=q.file_id AND submission_id=q.submission_id;');
 d:=replace(d,'swiftpress_abandoned_drafts.cleanup_file_due(f.id) IS DISTINCT FROM q.due_at',
 'coalesce(swiftpress_abandoned_drafts.cleanup_file_due(f.id), swiftpress_abandoned_draft_discovery.legacy_file_proven_due(f.id,v_path)) IS DISTINCT FROM q.due_at');
 EXECUTE d;
END $bridge$;

-- Bounded discovery of already-observed legacy originals; never create a queue
-- entry without rechecking current eligibility, exact ID/version and bytes.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.admit_due_legacy_objects()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE v record; admitted integer:=0;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled
  AND writer_boundary_enabled AND identity_mapping_ready AND writer_model_accepted)
 THEN RETURN 0; END IF;
 FOR v IN SELECT d.path,o.id,o.version,(o.metadata->>'size')::bigint bytes
  FROM swiftpress_abandoned_draft_discovery.discovered_objects d
  JOIN storage.objects o ON o.name=d.path AND o.bucket_id='order-files'
  JOIN swiftpress_abandoned_draft_discovery.daily_scan scan ON scan.singleton
  WHERE d.last_present AND d.last_run=scan.run_id
   AND d.object_id=o.id AND d.storage_version=o.version
   AND o.version IS NOT NULL AND o.metadata->>'size' ~ '^[0-9]+$'
   AND d.bytes=(o.metadata->>'size')::bigint
   AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q
      WHERE q.eventual_policy AND q.manifest->>'path'=d.path)
   AND swiftpress_abandoned_draft_discovery.legacy_path_due(d.path) IS NOT NULL
  ORDER BY d.last_seen_at,d.path LIMIT 10
 LOOP
  IF swiftpress_abandoned_draft_discovery.queue_legacy_path(v.path,v.id,v.version,v.bytes)
  THEN
   -- A new entry must be claimable in this SAME scheduler invocation.
   -- Never shorten the backoff for a previously executed retry generation.
   UPDATE swiftpress_abandoned_drafts.cleanup_queue q
     SET next_attempt_at=statement_timestamp()-interval '1 second'
     WHERE q.eventual_policy AND q.state='review'
      AND q.blocked_reason='eventual_retry_pending'
      AND q.manifest->>'path'=v.path
      AND NOT EXISTS (SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts a
          WHERE a.attempt_id=q.file_id);
   admitted:=admitted+1;
  END IF;
 END LOOP;
 RETURN admitted;
END $f$;

-- Existing executor, no new scheduler. Old queue and catalog admission feed the
-- same current-generation claim API, with full reauthorization at dispatch.
DO $claim$
DECLARE d text; marker text:=' FOR qr IN SELECT * FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy AND state=''review''';
BEGIN
 d:=replace(pg_get_functiondef('public.claim_abandoned_operational_retry()'::regprocedure),chr(13),'');
 IF position('PERFORM swiftpress_abandoned_draft_discovery.bridge_pending_file_queue();' in d)=0
 OR position(marker in d)=0 THEN RAISE EXCEPTION 'Claim integration baseline mismatch'; END IF;
 d:=replace(d, marker,
  ' PERFORM swiftpress_abandoned_draft_discovery.admit_due_legacy_objects();'||chr(10)||marker);
 EXECUTE d;
END $claim$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_file_proven_due(uuid,text),
 swiftpress_abandoned_draft_discovery.admit_due_legacy_objects()
 FROM PUBLIC,anon,authenticated,service_role;

RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_recovery_members)
 UNION ALL(SELECT * FROM cp03a_recovery_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION 'CP03A recovery role drift'; END IF;
END $post$;
COMMIT;