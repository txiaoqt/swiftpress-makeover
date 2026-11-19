-- Minimal permitted Photo retirement projection; no grants, policies or eligibility changes.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE photo_writer_meta ON COMMIT DROP AS SELECT to_jsonb(p)-'prosrc' value FROM pg_proc p WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure;
CREATE TEMP TABLE photo_writer_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR md5(replace(pg_get_functiondef('swiftpress_file_retention.classify(text)'::regprocedure),chr(13),''))<>'acdbfa81759036315bd09643cb4a9525'
 OR (SELECT nspowner FROM pg_namespace WHERE nspname='swiftpress_file_retention')<>'swiftpress_function_owner'::regrole
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner' AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls) THEN
 RAISE EXCEPTION 'Photo retention projection predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;

SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_file_retention.classify(p_path text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE sid uuid; oid uuid; s record; o record; deadline timestamptz; kind text; reason text;
 owners integer; w record; removed_photo record; revision_order uuid; expected_path text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_path IS NULL OR length(p_path)>1024 OR p_path~'[[:cntrl:]\\]' THEN
  RETURN jsonb_build_object('classification','review','deletion_ready',false,'reason','invalid_namespace'); END IF;
 IF p_path~'^tarpaulin-revisions/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}/[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}[.](pdf|png|jpg|jpeg)$' THEN
  revision_order:=split_part(p_path,'/',2)::uuid;
  SELECT submission_id INTO sid FROM public.orders WHERE id=revision_order AND service_code='tarpaulin_printing';
 END IF;
 SELECT count(DISTINCT x.submission_id),min(x.submission_id::text)::uuid INTO owners,oid FROM (
  SELECT submission_id FROM public.order_files WHERE
   (original_bucket='order-files' AND original_object_path=p_path) OR
   (preview_bucket='order-files' AND preview_object_path=p_path) OR
   (tarpaulin_layout_revision_bucket='order-files' AND tarpaulin_layout_revision_object_path=p_path)
  UNION SELECT submission_id FROM swiftpress_abandoned_drafts.writes WHERE bucket='order-files' AND object_path=p_path
  UNION SELECT sid WHERE sid IS NOT NULL) x;
 IF owners<>1 THEN RETURN jsonb_build_object('classification','review','deletion_ready',false,'reason','unknown_or_shared_owner'); END IF;
 sid:=oid;
 SELECT id,branch_id,customer_id,guest_session_id,order_type,origin,status,created_at,service_code INTO s FROM public.order_submissions WHERE id=sid;
 SELECT id,status,completed_at,created_at,pricing_snapshot INTO o FROM public.orders WHERE submission_id=sid;
 -- Explicit Photo retirement is independent of the active replacement. Only
 -- genuine current-model, closed exact-version writer evidence admits cleanup.
 IF s.service_code='photo_print' AND o.id IS NULL AND NOT EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid) THEN
  SELECT f.id,f.file_sequence,f.deleted_at INTO removed_photo FROM public.order_files f WHERE f.submission_id=sid AND f.original_bucket='order-files' AND f.original_object_path=p_path AND f.order_id IS NULL AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed' AND f.cleanup_claimed_at IS NULL AND f.cleanup_claim_id IS NULL;
  IF FOUND THEN
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;
   IF w.attempt_id IS NULL OR NOT w.managed OR NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
    OR w.logical_file_id IS DISTINCT FROM removed_photo.id OR w.logical_file_sequence IS DISTINCT FROM removed_photo.file_sequence
    OR w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at OR nullif(btrim(w.finality_reference),'') IS NULL
    OR w.storage_object_id IS NULL OR nullif(w.storage_version,'') IS NULL OR public.has_unresolved_draft_writes(sid,removed_photo.id) THEN
    RETURN jsonb_build_object('classification','photo_removed_review','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',false,'reason','writer_finality_missing');
   END IF;
   expected_path:=CASE WHEN s.order_type='registered' AND w.writer='registered_direct' THEN 'registered/'||s.customer_id::text ELSE CASE WHEN s.order_type='walk_in' AND w.writer='guest_signed' THEN 'walk-in/'||s.guest_session_id::text END END||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
   IF expected_path IS DISTINCT FROM p_path OR EXISTS(SELECT 1 FROM public.order_files f WHERE f.id<>removed_photo.id AND (f.original_object_path=p_path OR f.preview_object_path=p_path OR f.tarpaulin_layout_revision_object_path=p_path))
    OR NOT EXISTS(SELECT 1 FROM storage.objects x WHERE x.bucket_id='order-files' AND x.name=p_path AND x.id=w.storage_object_id AND x.version=w.storage_version) THEN
    RETURN jsonb_build_object('classification','photo_removed_review','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',false,'reason','identity_or_shared_reference_review');
   END IF;
   RETURN jsonb_build_object('classification','photo_removed_due','submission_id',sid,'order_id',NULL,'due_at',removed_photo.deleted_at,'deletion_ready',true,'reason',NULL);
  END IF;
 END IF;
 IF o.id IS NOT NULL THEN
  IF o.status IN ('pending','confirmed','processing','ready_for_claiming') THEN kind:='protected_order';
  ELSIF o.status='completed' AND o.completed_at IS NOT NULL AND isfinite(o.completed_at) AND o.completed_at>=o.created_at THEN
   deadline:=o.completed_at+interval '1 hour';
   kind:=CASE WHEN deadline>statement_timestamp() THEN 'completed_retained' ELSE 'completed_due' END;
  ELSE kind:='review'; reason:='order_lifecycle'; END IF;
 ELSE
  deadline:=s.created_at+interval '24 hours';
  kind:=CASE WHEN deadline>statement_timestamp() THEN 'active_draft' ELSE 'expired_draft' END;
  IF kind='expired_draft' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)) THEN
   kind:='payment_review'; reason:='payment_finality_or_recovery';
  END IF;
 END IF;

 IF kind IN ('completed_due','expired_draft') AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.participants
  WHERE submission_id=sid AND expires_at>statement_timestamp()) THEN
  kind:='review'; reason:='active_participant';
 END IF;
 IF kind='completed_due' AND EXISTS(SELECT 1 FROM public.payments p WHERE p.submission_id=sid
  AND (p.status='pending' OR p.exceptional_receipt OR (p.status<>'successful'
   AND NOT swiftpress_file_retention.noncollectible_payment(p.status::text,p.provider::text,p.exceptional_receipt,p.metadata)))) THEN
  kind:='payment_review'; reason:='payment_finality_or_recovery';
 END IF;
 IF kind IN ('completed_due','expired_draft') THEN
  IF o.id IS NULL AND s.status<>'expired' THEN reason:='expiration_pending';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND f.order_id IS NOT NULL AND f.order_id IS DISTINCT FROM o.id) THEN reason:='conflicting_order_reference';
  ELSIF revision_order IS NOT NULL AND revision_order IS DISTINCT FROM o.id THEN reason:='revision_order_mismatch';
  ELSIF EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=sid AND validation_status='pending') THEN reason:='validation_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.file_analyses a JOIN public.order_files f ON f.id=a.file_id WHERE f.submission_id=sid AND a.status IN ('queued','processing')) THEN reason:='analysis_unresolved';
  ELSIF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=sid AND public.has_unresolved_draft_writes(sid,f.id)) THEN reason:='writer_finality_missing';

  ELSIF EXISTS(SELECT 1 FROM swiftpress_historical_qa.files WHERE submission_id=sid) OR
    EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue q WHERE q.submission_id=sid) THEN reason:='existing_cleanup_authority';
  ELSIF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes x WHERE x.submission_id=sid AND
    (x.state NOT IN ('resolved','retired') OR x.admission_closed_at IS NULL OR x.finality_verified_at IS NULL
     OR x.finality_verified_at<x.admission_closed_at OR nullif(btrim(x.finality_reference),'') IS NULL
     OR (x.managed AND NOT swiftpress_abandoned_drafts.managed_model_current(x.attempt_id)))) THEN reason:='writer_unresolved';
  ELSIF revision_order IS NOT NULL THEN
   IF s.service_code IS DISTINCT FROM 'tarpaulin_printing'
    OR o.pricing_snapshot->'tarpaulin_configuration'->>'layout_design' IS DISTINCT FROM 'true'
    OR NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.order_id=o.id
      AND f.submission_id=sid AND f.deleted_at IS NULL
      AND swiftpress_file_retention.tarpaulin_revision_safe_after(
        o.status::text,o.completed_at,f.tarpaulin_layout_revision_approved_at,
        f.tarpaulin_layout_revision_version,statement_timestamp()))
   THEN reason:='revision_upload_window_or_approval_unproven'; END IF;
  ELSE
   SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE submission_id=sid AND bucket='order-files' AND object_path=p_path;
   -- Only qualified exclusive per-attempt namespaces carry deletion proof.
   -- Historical signed revision URLs do not yet have such a producer.
   IF w.attempt_id IS NULL OR NOT w.managed OR NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
    OR w.storage_object_id IS NULL OR nullif(w.storage_version,'') IS NULL THEN reason:='writer_finality_missing';
   ELSE
    IF w.writer='registered_direct' AND s.order_type='registered' AND s.customer_id IS NOT NULL THEN
     expected_path:='registered/'||s.customer_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='guest_signed' AND s.order_type='walk_in' AND s.guest_session_id IS NOT NULL THEN
     expected_path:='walk-in/'||s.guest_session_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='manual_managed' AND s.origin='staff_initiated' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NULL THEN
     expected_path:='manual/'||s.branch_id::text||'/'||sid::text||'/'||w.logical_file_sequence::text||'/'||w.attempt_id::text;
    ELSIF w.writer='validator' AND w.logical_file_id IS NOT NULL THEN
     expected_path:='validation-previews/registered/'||sid::text||'/'||w.logical_file_id::text||'/'||w.attempt_id::text||'.pdf';
    END IF;
    IF expected_path IS DISTINCT FROM p_path THEN reason:='namespace_or_writer_model_unsupported'; END IF;
   END IF;
  END IF;
 END IF;
 RETURN jsonb_build_object('classification',kind,'submission_id',sid,'order_id',o.id,'due_at',deadline,
  'deletion_ready',kind IN ('completed_due','expired_draft') AND reason IS NULL,'reason',reason);
END $function$;
SET LOCAL ROLE postgres;

REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF (SELECT value FROM photo_writer_meta) IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid='swiftpress_file_retention.classify(text)'::regprocedure)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM photo_writer_members) UNION ALL (SELECT * FROM photo_writer_members EXCEPT SELECT * FROM pg_auth_members))
 OR (SELECT nspowner FROM pg_namespace WHERE nspname='swiftpress_file_retention')<>'swiftpress_function_owner'::regrole THEN RAISE EXCEPTION 'Photo retention projection authority drift' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
