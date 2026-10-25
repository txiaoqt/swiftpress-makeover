BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- Additive targeted correction after 140000. No activation or coordinator changes.
-- Only new, currently enqueueable resolved work should independently wake cron.
-- Deliberately inspect all resolved attempts, including those behind the cursor:
-- the unchanged coordinator must reach its empty tail and wrap to that work.
-- Existing queue tombstones never need another enqueue; their own branches remain.
CREATE TEMP TABLE cp03a_resolved_readiness_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
CREATE TEMP TABLE cp03a_resolved_readiness_functions ON COMMIT DROP AS
 SELECT p.oid,to_jsonb(p)-'prosrc' AS metadata,p.prosrc FROM pg_proc p WHERE p.oid IN (
 'swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure,
 'public.abandoned_draft_schedule_ready()'::regprocedure,
 'public.coordinate_abandoned_draft_cleanup(integer,integer)'::regprocedure);
DO $guard$ BEGIN
 IF current_user<>'postgres'
  OR EXISTS(SELECT 1 FROM cp03a_resolved_readiness_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication)
  OR (SELECT count(*) FROM cp03a_resolved_readiness_functions)<>3
  OR EXISTS(SELECT 1 FROM pg_proc WHERE oid IN (SELECT oid FROM cp03a_resolved_readiness_functions)
   AND (proowner<>'swiftpress_function_owner'::regrole OR NOT prosecdef))
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure),chr(13),''))<>'ec996dac589262095d2fbfbf504b5068'
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='public.abandoned_draft_schedule_ready()'::regprocedure),chr(13),''))<>'625f67115e65c28d0a0698cf279b7d95'
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='public.coordinate_abandoned_draft_cleanup(integer,integer)'::regprocedure),chr(13),''))<>'7aa4e36818466f7a01dadd539872115a' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Resolved-write readiness baseline or installation authority requires review'; END IF;
END $guard$;
-- Temporary SET authority only, preserving existing ADMIN-only memberships.
-- No public-schema CREATE or new function/table EXECUTE/data grant is needed.
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_draft_discovery.legacy_schedule_ready() RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator c
  WHERE c.singleton AND c.schedule_enabled AND c.lifecycle_enabled AND (
   EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE abandoned_at IS NULL AND automatic_armed AND disconnect_after<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.status='open' AND g.sanitized_at IS NULL AND g.submission_expires_at<=statement_timestamp()
    AND NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.guest_session_id=g.id
     AND (s.configuration_locked_at IS NOT NULL OR s.status<>'draft'
      OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
      OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id))))
   OR EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.status='anchored' AND g.sanitized_at IS NULL AND g.fallback_expires_at<=statement_timestamp()
    AND NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.guest_session_id=g.id
     AND (s.configuration_locked_at IS NOT NULL OR s.status<>'draft'
      OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
      OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id))))
   OR (c.eligibility_enabled AND EXISTS(
    SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.state='resolved' AND (
     EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
      WHERE f.id=w.logical_file_id
       AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=f.id)
       -- Read-only equivalent of cleanup_file_due and has_unresolved_draft_writes.
       -- Do not call service-authenticated helpers from the postgres cron probe.
       AND f.deleted_at IS NULL AND f.cleanup_claimed_at IS NULL AND f.order_id IS NULL
       AND s.configuration_locked_at IS NULL
       AND NOT EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
       AND NOT EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND order_id IS NOT NULL)
       AND NOT EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
       AND NOT EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=f.id AND status IN ('queued','processing'))
       AND f.original_bucket IS NOT NULL AND f.original_object_path IS NOT NULL
       AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes mw
        WHERE mw.submission_id=s.id AND (mw.logical_file_id=f.id OR mw.logical_file_sequence=f.file_sequence)
         AND mw.managed AND NOT swiftpress_abandoned_drafts.managed_model_current(mw.attempt_id))
       AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes uw WHERE uw.submission_id=s.id
        AND (uw.logical_file_id=f.id OR uw.logical_file_sequence=f.file_sequence
         OR (uw.bucket='order-files' AND uw.object_path='validation-previews/registered/'||s.id::text||'/'||f.id::text||'.pdf'))
        AND (uw.state NOT IN ('resolved','retired') OR uw.admission_closed_at IS NULL
         OR uw.finality_verified_at IS NULL OR uw.finality_verified_at<uw.admission_closed_at OR uw.finality_reference IS NULL))
       AND NOT EXISTS(SELECT 1 FROM public.order_files other_file
        CROSS JOIN LATERAL (VALUES(f.original_bucket,f.original_object_path),(f.preview_bucket,f.preview_object_path)) obj(bucket,path)
        WHERE other_file.id<>f.id AND obj.path IS NOT NULL AND
         ((other_file.original_bucket=obj.bucket AND other_file.original_object_path=obj.path)
          OR (other_file.preview_bucket=obj.bucket AND other_file.preview_object_path=obj.path)))
       AND ((s.order_type='registered' AND s.status='expired' AND s.guest_session_id IS NULL
         AND f.storage_scope='registered' AND f.original_bucket='order-files'
         AND public.cp03a_file_path_matches(f.original_object_path,'registered/'||s.customer_id::text||'/'||s.id::text||'/'||f.file_sequence::text)
         AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions ds WHERE ds.submission_id=s.id
          AND ds.customer_id=s.customer_id AND ds.abandoned_at<=statement_timestamp()))
        OR (s.order_type='walk_in' AND swiftpress_abandoned_drafts.guest_due(f.id)<=statement_timestamp()))
       AND (f.preview_object_path IS NULL OR (f.preview_bucket='order-files'
        AND public.cp03a_file_path_matches(f.preview_object_path,'validation-previews/registered/'||s.id::text||'/'||f.id::text||'.pdf')))
       -- Mirror enqueue's exact manifest cardinality, including original/preview evidence.
       AND (SELECT count(*) FROM (VALUES(f.original_bucket,f.original_object_path),(f.preview_bucket,f.preview_object_path)) obj(bucket,path)
        JOIN swiftpress_abandoned_drafts.writes ew ON ew.submission_id=s.id AND ew.bucket=obj.bucket AND ew.object_path=obj.path
         AND ew.state='resolved' AND ew.admission_closed_at IS NOT NULL AND ew.finality_verified_at>=ew.admission_closed_at
         AND length(btrim(ew.finality_reference)) BETWEEN 1 AND 200
        LEFT JOIN storage.objects o ON o.bucket_id=obj.bucket AND o.name=obj.path
        WHERE obj.path IS NOT NULL)=(1+(f.preview_object_path IS NOT NULL)::integer)
       AND NOT EXISTS(SELECT 1 FROM (VALUES(f.original_bucket,f.original_object_path),(f.preview_bucket,f.preview_object_path)) obj(bucket,path)
        WHERE obj.path IS NOT NULL AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes ew
         WHERE ew.submission_id=s.id AND ew.bucket=obj.bucket AND ew.object_path=obj.path
          AND ew.state IN ('resolved','retired') AND ew.admission_closed_at IS NOT NULL
          AND ew.finality_verified_at>=ew.admission_closed_at AND ew.finality_reference IS NOT NULL)))
     OR (w.managed AND w.writer_phase='storage_accepted' AND w.admission_closed_at IS NOT NULL
      AND w.finality_verified_at>=w.admission_closed_at AND w.writer_closed_at IS NOT NULL
      AND w.capability_resolved_at IS NOT NULL AND w.finality_reference IS NOT NULL
      AND swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
      AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE file_id=w.attempt_id)
      AND NOT EXISTS(SELECT 1 FROM public.order_files WHERE id=w.attempt_id)
      AND EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=w.submission_id
       AND s.configuration_locked_at IS NULL
       AND NOT EXISTS(SELECT 1 FROM public.orders WHERE submission_id=s.id)
       AND NOT EXISTS(SELECT 1 FROM public.payments WHERE submission_id=s.id)
       AND NOT EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=s.id AND order_id IS NOT NULL)
       AND NOT EXISTS(SELECT 1 FROM public.order_files WHERE (original_bucket=w.bucket AND original_object_path=w.object_path)
        OR (preview_bucket=w.bucket AND preview_object_path=w.object_path))
       AND NOT EXISTS(SELECT 1 FROM public.file_analyses WHERE file_id=w.logical_file_id AND status IN ('queued','processing'))
       AND ((s.order_type='registered' AND s.status='expired' AND s.guest_session_id IS NULL
         AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions ds WHERE ds.submission_id=s.id
          AND ds.customer_id=s.customer_id AND ds.abandoned_at<=statement_timestamp()))
        OR (s.order_type='walk_in' AND s.customer_id IS NULL AND EXISTS(
         SELECT 1 FROM public.guest_sessions g LEFT JOIN public.order_files f ON f.id=w.logical_file_id AND f.submission_id=s.id
          WHERE g.id=s.guest_session_id AND g.status='terminated' AND g.sanitized_at IS NOT NULL
           AND greatest(g.sanitized_at+interval '24 hours',coalesce(f.retention_delete_at,g.sanitized_at+interval '24 hours'))<=statement_timestamp())))
       AND public.cp03a_file_path_matches(w.object_path,CASE
        WHEN w.writer='validator' AND w.logical_file_id IS NOT NULL
         THEN 'validation-previews/registered/'||s.id::text||'/'||w.logical_file_id::text||'.pdf'
        WHEN w.writer='registered_direct' AND s.order_type='registered'
         THEN 'registered/'||s.customer_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text
        WHEN w.writer='guest_signed' AND s.order_type='walk_in'
         THEN 'walk-in/'||s.guest_session_id::text||'/'||s.id::text||'/'||w.logical_file_sequence::text END))
      AND NOT EXISTS(SELECT 1 FROM storage.objects o WHERE o.bucket_id=w.bucket AND o.name=w.object_path
       AND o.id IS DISTINCT FROM w.storage_object_id)))))
   OR (c.writer_model_accepted AND c.identity_mapping_ready AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain'))
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer_phase IN ('prepared','receiving') AND state='uncertain')
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.executions WHERE state='active' AND lease_until<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.reconciliation
    WHERE review_reason IS NULL AND next_check_at<=statement_timestamp())
   OR EXISTS(SELECT 1 FROM swiftpress_abandoned_draft_discovery.daily_scan WHERE retry_at<=statement_timestamp() AND (phase IN ('inventory','history') OR (phase='idle' AND next_start_at<=statement_timestamp())))
   OR (c.deletion_enabled AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE state IN ('ready','retry') AND next_attempt_at<=statement_timestamp()))))
 $f$;
RESET ROLE;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_resolved_readiness_members)
 UNION ALL (SELECT * FROM cp03a_resolved_readiness_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
  OR EXISTS(SELECT 1 FROM cp03a_resolved_readiness_functions b LEFT JOIN pg_proc p ON p.oid=b.oid
   WHERE to_jsonb(p)-'prosrc' IS DISTINCT FROM b.metadata
    OR (p.oid<>'swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure AND p.prosrc IS DISTINCT FROM b.prosrc))
  OR md5(replace((SELECT prosrc FROM pg_proc WHERE oid='swiftpress_abandoned_draft_discovery.legacy_schedule_ready()'::regprocedure),chr(13),''))<>'bb35b2447151e2847411868f0bfc89a2' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Resolved-write readiness metadata or authority restoration failed'; END IF;
END $post$;
COMMIT;
