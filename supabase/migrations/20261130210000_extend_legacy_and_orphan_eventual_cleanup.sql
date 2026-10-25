BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- CP03A: reuse the existing ONE version-specific eventual cleanup worker for
-- Registered/Guest legacy draft attachments and positively attributable orphans.
-- Unknown ownership, live upload authority, orders, payments, active analyses,
-- active sessions and replacement identities are never deletion authority.
CREATE TEMP TABLE cp03a_universal_members ON COMMIT DROP AS
SELECT roleid,member,grantor,admin_option,inherit_option,set_option
 FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres'
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM cp03a_universal_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
 OR to_regprocedure('public.claim_abandoned_operational_retry()') IS NULL
 OR to_regprocedure('swiftpress_abandoned_draft_discovery.retry_path_due(uuid)') IS NULL
 OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active')
 THEN RAISE EXCEPTION USING ERRCODE='55000', MESSAGE='Universal cleanup baseline requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
CREATE POLICY cp03a_legacy_catalog_identity ON storage.objects FOR SELECT TO swiftpress_function_owner
USING (bucket_id='order-files' AND public.swiftpress_is_service_role_request() AND
 (EXISTS(SELECT 1 FROM public.order_files f WHERE
    (f.original_bucket=objects.bucket_id AND f.original_object_path=objects.name) OR
    (f.preview_bucket=objects.bucket_id AND f.preview_object_path=objects.name))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.eventual_policy
     AND q.manifest->>'source_type'='legacy' AND q.manifest->>'path'=objects.name)
  OR EXISTS(SELECT 1 FROM public.order_submissions s WHERE
    (s.order_type='registered' AND s.customer_id IS NOT NULL AND
     objects.name LIKE 'registered/'||s.customer_id::text||'/'||s.id::text||'/%')
    OR (s.order_type='walk_in' AND s.guest_session_id IS NOT NULL AND
     objects.name LIKE 'walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/%')
    OR objects.name LIKE 'validation-previews/registered/'||s.id::text||'/%')));

SET LOCAL ROLE swiftpress_function_owner;

-- The Storage row is never an entitlement by itself. Require a canonical
-- submission, its terminal abandonment/retention, and no live attachments.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(p_path text)
RETURNS timestamptz LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s record; f record; v_due timestamptz; v_sub uuid; v_seq integer;
 v_guest boolean; v_preview boolean; v_customer uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_path IS NULL OR length(p_path)>1024 OR p_path~'[[:cntrl:]\\]' THEN RETURN NULL; END IF;
 v_guest:=p_path~'^walk-in/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*(/[0-9a-f-]{36})?
 v_preview:=p_path~'^validation-previews/registered/[0-9a-f-]{36}/[0-9a-f-]{36}(/[0-9a-f-]{36})?[.]pdf
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*(/[0-9a-f-]{36})?)
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Managed paths linked to an abandoned draft are eligible only when the
 -- corresponding registered file passes cleanup_file_due and every writer
 -- in the submission is closed; unregistered managed paths use queue_retry.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.object_path=p_path AND w.bucket='order-files'
   AND w.managed AND NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=v_submission
    AND ((f.original_bucket='order-files' AND f.original_object_path=p_path)
      OR (f.preview_bucket='order-files' AND f.preview_object_path=p_path))))
 THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL OR fid IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
;
 v_preview:=p_path~'^validation-previews/registered/[0-9a-f-]{36}/[0-9a-f-]{36}[.]pdf$';
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*$')
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Existing managed writer paths must use their stronger managed authority.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
   WHERE bucket='order-files' AND object_path=p_path AND managed) THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
;
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*$')
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Existing managed writer paths must use their stronger managed authority.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
   WHERE bucket='order-files' AND object_path=p_path AND managed) THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
;
 v_preview:=p_path~'^validation-previews/registered/[0-9a-f-]{36}/[0-9a-f-]{36}[.]pdf$';
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*$')
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Existing managed writer paths must use their stronger managed authority.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
   WHERE bucket='order-files' AND object_path=p_path AND managed) THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
)
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Existing managed writer paths must use their stronger managed authority.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
   WHERE bucket='order-files' AND object_path=p_path AND managed) THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
;
 v_preview:=p_path~'^validation-previews/registered/[0-9a-f-]{36}/[0-9a-f-]{36}[.]pdf$';
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*$')
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Existing managed writer paths must use their stronger managed authority.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
   WHERE bucket='order-files' AND object_path=p_path AND managed) THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
;
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*$')
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Existing managed writer paths must use their stronger managed authority.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
   WHERE bucket='order-files' AND object_path=p_path AND managed) THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
;
 v_preview:=p_path~'^validation-previews/registered/[0-9a-f-]{36}/[0-9a-f-]{36}[.]pdf$';
 IF NOT (v_guest OR v_preview OR p_path~'^registered/[0-9a-f-]{36}/[0-9a-f-]{36}/[1-9][0-9]*$')
 THEN RETURN NULL; END IF;
 -- Cast only after basic path-shape checks. A malformed UUID fails closed
 -- through the regex below rather than reaching a user-controlled cast.
 IF v_preview THEN
   IF split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
   THEN RETURN NULL; END IF;
   v_sub:=split_part(p_path,'/',3)::uuid;
 ELSE
   IF split_part(p_path,'/',2)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR split_part(p_path,'/',3)!~'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
      OR length(split_part(p_path,'/',4))>9 THEN RETURN NULL; END IF;
   v_customer:=split_part(p_path,'/',2)::uuid;
   v_sub:=split_part(p_path,'/',3)::uuid;
   v_seq:=split_part(p_path,'/',4)::integer;
 END IF;
 SELECT * INTO s FROM public.order_submissions WHERE id=v_sub;
 IF NOT FOUND OR s.configuration_locked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=v_sub)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v_sub AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants WHERE submission_id=v_sub AND expires_at>statement_timestamp())
  OR EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files x ON x.id=a.file_id
     WHERE x.submission_id=v_sub AND a.status IN ('queued','processing'))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=v_sub AND
    (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
     OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at))
  THEN RETURN NULL; END IF;
 IF s.order_type='registered' AND s.guest_session_id IS NULL AND s.customer_id IS NOT NULL
  AND s.status='expired' THEN
   IF NOT v_preview AND (v_guest OR v_customer IS DISTINCT FROM s.customer_id) THEN RETURN NULL; END IF;
   SELECT abandoned_at INTO v_due FROM swiftpress_abandoned_drafts.sessions
    WHERE submission_id=v_sub AND customer_id=s.customer_id AND abandoned_at IS NOT NULL;
 ELSIF s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NOT NULL THEN
   IF NOT v_preview AND (NOT v_guest OR v_customer IS DISTINCT FROM s.guest_session_id) THEN RETURN NULL; END IF;
   SELECT g.sanitized_at+interval '24 hours' INTO v_due FROM public.guest_sessions g
    WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL;
 ELSE RETURN NULL; END IF;
 IF v_due IS NULL OR v_due>statement_timestamp() THEN RETURN NULL; END IF;
 -- Linked files obey their own stricter retention deadline, identity and
 -- protection predicate. Deleted-but-unremoved files retain the same safeguards.
 SELECT * INTO f FROM public.order_files WHERE submission_id=v_sub AND
  ((original_bucket='order-files' AND original_object_path=p_path)
    OR (preview_bucket='order-files' AND preview_object_path=p_path))
 ORDER BY id LIMIT 1;
 IF FOUND THEN
  IF f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL OR
    (f.deleted_at IS NOT NULL AND f.deletion_reason IS DISTINCT FROM 'customer_removed_before_proceed')
    OR (f.retention_delete_at IS NOT NULL AND f.retention_delete_at>statement_timestamp())
    OR public.has_unresolved_draft_writes(v_sub,f.id)
  THEN RETURN NULL; END IF;
  IF f.deleted_at IS NULL THEN
   v_due:=swiftpress_abandoned_drafts.cleanup_file_due(f.id);
   IF v_due IS NULL THEN RETURN NULL; END IF;
  END IF;
 ELSE
  -- Orphans may be attributed to a terminal submission only when they do not
  -- conflict with any registered attachment or outstanding write reservation.
  IF NOT v_preview AND EXISTS(SELECT 1 FROM public.order_files
    WHERE submission_id=v_sub AND file_sequence=v_seq AND deleted_at IS NULL)
   THEN RETURN NULL; END IF;
  IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
    WHERE bucket='order-files' AND object_path=p_path) THEN RETURN NULL; END IF;
 END IF;
 IF EXISTS(SELECT 1 FROM public.order_files other_file WHERE
    (other_file.original_bucket='order-files' AND other_file.original_object_path=p_path)
     OR (other_file.preview_bucket='order-files' AND other_file.preview_object_path=p_path))
    AND other_file.submission_id<>v_sub
 THEN RETURN NULL; END IF;
 RETURN v_due;
END $f$;

-- Protect owner-visible catalog queries by exact, service-scoped paths.


-- Give a legacy path a stable queue identity for arbitrarily many immutable
-- generations. No existing queue manifest, outcome or receipt is overwritten.
CREATE FUNCTION swiftpress_abandoned_draft_discovery.queue_legacy_path(
 p_path text,p_id uuid,p_version text,p_bytes bigint) RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET statement_timeout='5s' AS $f$
DECLARE v_due timestamptz; v_submission uuid; v_id uuid; v_manifest jsonb; v_current record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE singleton AND lifecycle_enabled AND eligibility_enabled AND deletion_enabled) THEN RETURN false; END IF;
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR p_id IS NULL OR nullif(btrim(p_version),'') IS NULL
   OR p_bytes IS NULL OR p_bytes<0 OR length(p_version)>128 THEN RETURN false; END IF;
 v_submission:=split_part(p_path,'/',3)::uuid;
 PERFORM 1 FROM public.order_submissions WHERE id=v_submission FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[p_path]);
 v_due:=swiftpress_abandoned_draft_discovery.legacy_path_due(p_path);
 IF v_due IS NULL OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE bucket_id='order-files'
  AND name=p_path AND id=p_id AND version::text=p_version AND metadata->>'size'=p_bytes::text)
 THEN RETURN false; END IF;
 -- Existing managed writer paths must use their stronger managed authority.
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes
   WHERE bucket='order-files' AND object_path=p_path AND managed) THEN RETURN false; END IF;
 SELECT * INTO v_current FROM swiftpress_abandoned_drafts.cleanup_queue
  WHERE eventual_policy AND manifest->>'path'=p_path FOR UPDATE;
 IF FOUND THEN
   UPDATE swiftpress_abandoned_drafts.cleanup_queue SET blocked_reason='eventual_retry_pending',
    next_attempt_at=least(next_attempt_at,statement_timestamp()+interval '15 minutes')
   WHERE file_id=v_current.file_id AND state='review'
    AND manifest->>'source_type'='legacy'
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.retry_attempts
        WHERE attempt_id=v_current.file_id AND finished_at IS NULL);
   RETURN FOUND;
 END IF;
 v_id:=gen_random_uuid();
 v_manifest:=jsonb_build_object('policy','eventual_observation','source_type','legacy',
  'bucket','order-files','path',p_path,'object_id',p_id,'storage_version',p_version,'bytes',p_bytes,
  'attempt_id',v_id,'submission_id',v_submission,'resource_kind','file',
  'objects',jsonb_build_array(jsonb_build_object('bucket','order-files','path',p_path,
      'object_id',p_id,'storage_version',p_version,'evidence_id',v_id)));
 INSERT INTO swiftpress_abandoned_drafts.cleanup_queue(file_id,submission_id,due_at,manifest,
  manifest_digest,resource_kind,eventual_policy,state,blocked_reason)
 VALUES(v_id,v_submission,v_due,v_manifest,encode(sha256(convert_to(v_manifest::text,'UTF8')),'hex'),
   'file',true,'review','eventual_retry_pending');
 RETURN true;
END $f$;

-- The existing worker uses the same retry permission and fresh pinning for
-- both managed and positively proven legacy paths.
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.retry_path_due(p_attempt uuid)
RETURNS timestamptz LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(
  (SELECT swiftpress_abandoned_draft_discovery.legacy_path_due(q.manifest->>'path')
   FROM swiftpress_abandoned_drafts.cleanup_queue q
   WHERE q.file_id=p_attempt AND q.eventual_policy AND q.manifest->>'source_type'='legacy'),
  (SELECT swiftpress_abandoned_draft_discovery.operational_due(rw.attempt_id)
   FROM swiftpress_abandoned_drafts.writes rw JOIN public.order_submissions rs ON rs.id=rw.submission_id
   JOIN swiftpress_abandoned_drafts.coordinator rc ON rc.singleton
   WHERE rw.attempt_id=p_attempt AND rw.managed AND
    ((rs.order_type='registered' AND rs.guest_session_id IS NULL)
      OR (rs.order_type='walk_in' AND rs.customer_id IS NULL AND rs.guest_session_id IS NOT NULL))
    AND rc.writer_model_accepted AND rc.identity_mapping_ready AND rc.writer_boundary_enabled
    AND rw.storage_model_digest=rc.writer_model_image_digest
    AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ow
      WHERE ow.submission_id=rs.id AND (NOT ow.managed OR
       (ow.writer_phase='storage_accepted'
        AND ow.storage_model_digest IS DISTINCT FROM rc.writer_model_image_digest))))
 );
$f$;

-- Minimal additive change to the existing scan. The older managed path
-- branches stay intact; legacy candidates are queued only after SQL checks.
DO $discovery$
DECLARE definition text; old_fragment text; new_fragment text;
BEGIN
 definition:=replace(pg_get_functiondef('public.commit_abandoned_storage_page(uuid,uuid,text,text,text,jsonb)'::regprocedure),chr(13),'');
 old_fragment:=$old$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$old$;
 new_fragment:=$new$  IF fid IS NULL AND w.attempt_id IS NOT NULL THEN
   due:=swiftpress_abandoned_draft_discovery.retry_path_due(w.attempt_id);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_retry(w.attempt_id,o.object_id,o.storage_version,o.bytes);
   END IF;
  ELSIF w.attempt_id IS NULL THEN
   due:=swiftpress_abandoned_draft_discovery.legacy_path_due(o.path);
   IF due IS NOT NULL THEN
    c:='eligible_candidate';
    PERFORM swiftpress_abandoned_draft_discovery.queue_legacy_path(o.path,o.object_id,o.storage_version,o.bytes);
   END IF;
  END IF;
$new$;
 IF (length(definition)-length(replace(definition,old_fragment,'')))/length(old_fragment)<>1
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage discovery baseline drift'; END IF;
 EXECUTE replace(definition,old_fragment,new_fragment);
END $discovery$;

REVOKE ALL ON FUNCTION swiftpress_abandoned_draft_discovery.legacy_path_due(text),
 swiftpress_abandoned_draft_discovery.queue_legacy_path(text,uuid,text,bigint) FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_universal_members)
  UNION ALL (SELECT * FROM cp03a_universal_members EXCEPT
   SELECT roleid,member,grantor,admin_option,inherit_option,set_option
    FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
 THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Cleanup authority restoration failed'; END IF;
END $post$;
COMMIT;
