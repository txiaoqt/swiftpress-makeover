BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE cp03a_handoff_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres'
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM cp03a_handoff_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
 OR to_regprocedure('swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint)') IS NULL
 OR to_regprocedure('public.claim_abandoned_operational_retry()') IS NULL
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state IN ('active','review'))
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A queue handoff baseline requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

-- The historical manifest is NEVER promoted by relabeling its eventual_policy.
-- Independently authorize an exact live Storage generation into a separate,
-- immutable legacy retry manifest. Mark the old record REVIEW only after success.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog
SET statement_timeout='5s' SET lock_timeout='1s' AS $f$
DECLARE q record; f record; o record; n integer:=0; v_path text; v_due timestamptz;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator
   WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled
    AND writer_boundary_enabled AND identity_mapping_ready AND writer_model_accepted)
 THEN RETURN 0; END IF;
 FOR q IN SELECT file_id,submission_id,due_at,manifest FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE NOT eventual_policy AND resource_kind='file' AND state IN ('ready','retry')
   AND next_attempt_at<=statement_timestamp() AND due_at<=statement_timestamp()
  ORDER BY next_attempt_at,file_id LIMIT 10
 LOOP
  PERFORM 1 FROM public.order_submissions WHERE id=q.submission_id FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE; END IF;
  PERFORM 1 FROM swiftpress_abandoned_drafts.cleanup_queue
   WHERE file_id=q.file_id AND NOT eventual_policy AND state IN ('ready','retry') FOR UPDATE SKIP LOCKED;
  IF NOT FOUND THEN CONTINUE; END IF;
  SELECT * INTO f FROM public.order_files
   WHERE id=q.file_id AND submission_id=q.submission_id FOR UPDATE;
  IF NOT FOUND OR f.deleted_at IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL
   OR f.order_id IS NOT NULL OR f.original_bucket IS DISTINCT FROM 'order-files'
   OR f.original_object_path IS NULL OR f.preview_object_path IS NOT NULL
   OR jsonb_array_length(q.manifest->'objects') IS DISTINCT FROM 1
   OR q.manifest->'objects'->0->>'path' IS DISTINCT FROM f.original_object_path
   OR q.manifest->'objects'->0->>'bucket' IS DISTINCT FROM 'order-files'
  THEN CONTINUE; END IF;
  v_path:=f.original_object_path;
  PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[v_path]);
  v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(v_path);
  IF v_due IS NULL OR v_due>statement_timestamp()
   OR swiftpress_abandoned_drafts.cleanup_file_due(f.id) IS DISTINCT FROM q.due_at
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue
       WHERE eventual_policy AND manifest->>'path'=v_path)
  THEN CONTINUE; END IF;
  SELECT id,version,metadata INTO o FROM storage.objects
   WHERE bucket_id='order-files' AND name=v_path;
  IF NOT FOUND OR o.id::text IS DISTINCT FROM q.manifest->'objects'->0->>'object_id'
    OR o.version::text IS DISTINCT FROM q.manifest->'objects'->0->>'storage_version'
    OR o.version IS NULL OR o.metadata->>'size' !~ '^[0-9]+$'
  THEN CONTINUE; END IF;
  IF swiftpress_abandoned_draft_discovery.queue_legacy_path(v_path,o.id,o.version::text,(o.metadata->>'size')::bigint) THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue
    SET state='review',blocked_reason='superseded_by_eventual_handoff'
    WHERE file_id=q.file_id AND NOT eventual_policy AND state IN ('ready','retry');
   n:=n+1;
  END IF;
 END LOOP;
 RETURN n;
END $f$;

-- Use the already enabled eventual worker; do not reenable the disabled legacy executor.
DO $patch$
DECLARE d text; marker text:=' FOR qr IN SELECT * FROM swiftpress_abandoned_drafts.cleanup_queue WHERE eventual_policy AND state=''review''';
BEGIN
 d:=replace(pg_get_functiondef('public.claim_abandoned_operational_retry()'::regprocedure),chr(13),'');
 IF (length(d)-length(replace(d,marker,'')))/length(marker)<>1 THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A retry claim baseline drift'; END IF;
 EXECUTE replace(d,marker,
  ' PERFORM swiftpress_abandoned_draft_discovery.bridge_pending_file_queue();'||chr(10)||marker);
END $patch$;
REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()
 FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole
   EXCEPT SELECT * FROM cp03a_handoff_members)
  UNION ALL
  (SELECT * FROM cp03a_handoff_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR EXISTS(SELECT 1 FROM pg_proc p WHERE p.oid IN
   ('swiftpress_abandoned_draft_discovery.bridge_pending_file_queue()'::regprocedure,
    'public.claim_abandoned_operational_retry()'::regprocedure)
    AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef))
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='CP03A handoff authority drift'; END IF;
END $post$;
COMMIT;
