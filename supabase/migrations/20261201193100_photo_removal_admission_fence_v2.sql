-- Photo replacement generations are not active-file capacity. Parent locking,
-- slot generation, exact Storage receipt and service limits remain authoritative.
-- Additive correction after the verified 316-source tail; never edit applied history.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE photo_fence_meta ON COMMIT DROP AS SELECT to_jsonb(p)-'prosrc' value FROM pg_proc p WHERE oid='swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure;
CREATE TEMP TABLE photo_fence_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),chr(13),''))<>'ab87c872670ba3bc76e0e0e9a7222fdd'
 OR (SELECT nspowner FROM pg_namespace WHERE nspname='swiftpress_abandoned_drafts')<>'swiftpress_function_owner'::regrole
 OR NOT EXISTS(SELECT 1 FROM pg_roles WHERE rolname='swiftpress_function_owner' AND NOT rolcanlogin AND NOT rolsuper AND NOT rolbypassrls) THEN
 RAISE EXCEPTION 'Managed Photo registration predecessor requires review' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;

SET LOCAL ROLE swiftpress_function_owner;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.register_upload(p_attempt_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
 SET lock_timeout TO '2s'
AS $function$
DECLARE v record; s record; c record; o record; v_file uuid:=gen_random_uuid(); v_ext text;
BEGIN
 SELECT submission_id INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Managed upload unavailable'; END IF;
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(v.submission_id);
 SELECT * INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id FOR UPDATE;
 -- The parent is already locked by assert_upload_open. A replacement must be
 -- admitted after explicit removal, not resurrect an older prefetched ticket.
 IF EXISTS(SELECT 1 FROM public.order_submissions submission_scope WHERE submission_scope.id=v.submission_id AND submission_scope.service_code='photo_print')
  AND EXISTS(SELECT 1 FROM public.order_files removed_photo WHERE removed_photo.submission_id=v.submission_id
   AND removed_photo.deleted_at IS NOT NULL AND removed_photo.deletion_reason='customer_removed_before_proceed'
   AND v.admitted_at<=removed_photo.deleted_at) THEN
  RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Photo admission predates explicit file removal';
 END IF;
 PERFORM swiftpress_abandoned_drafts.assert_storage_receipt(p_attempt_id);
 PERFORM swiftpress_manual.assert_portal_registration(p_attempt_id);
 IF v.logical_file_id IS NOT NULL THEN
  IF EXISTS(SELECT 1 FROM public.order_files WHERE id=v.logical_file_id AND submission_id=v.submission_id AND original_object_path=v.object_path AND deleted_at IS NULL) THEN
   RETURN v.logical_file_id; END IF;
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Registered attempt cannot be reused';
 END IF;
 IF v.registration_blocked_at IS NOT NULL OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots
  WHERE submission_id=v.submission_id AND file_sequence=v.logical_file_sequence AND generation=v.slot_generation) THEN
  RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Stale logical file generation'; END IF;
 IF v.writer_phase<>'storage_accepted' OR v.storage_object_id IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage acceptance not observed'; END IF;
 SELECT order_type,customer_id,guest_session_id,service_code INTO s FROM public.order_submissions WHERE id=v.submission_id;
 SELECT maximum_files,maximum_file_size_bytes,allowed_extensions,allowed_mime_types INTO c
  FROM public.public_service_catalog WHERE code=s.service_code;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Current service limits unavailable'; END IF;
 SELECT id,metadata,version INTO o FROM storage.objects WHERE id=v.storage_object_id AND bucket_id=v.bucket AND name=v.object_path;
 v_ext:=lower(regexp_replace(v.original_file_name,'^.*\.',''));
 IF NOT FOUND OR o.version IS NULL OR o.version::text IS DISTINCT FROM v.storage_version OR o.metadata IS NULL OR (s.service_code<>'photo_print' AND v.logical_file_sequence>c.maximum_files)
  OR (s.service_code='photo_print' AND (SELECT count(*) FROM public.order_files f WHERE f.submission_id=v.submission_id AND f.deleted_at IS NULL)>=c.maximum_files) OR v.declared_size_bytes>c.maximum_file_size_bytes
  OR NOT v_ext=ANY(c.allowed_extensions) OR NOT v.declared_mime_type=ANY(c.allowed_mime_types)
  OR o.metadata->>'size' IS DISTINCT FROM v.declared_size_bytes::text
  OR lower(btrim(o.metadata->>'mimetype')) IS DISTINCT FROM v.declared_mime_type THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='Managed object does not meet service rules'; END IF;
 IF EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=v.submission_id AND file_sequence=v.logical_file_sequence) THEN
  RAISE EXCEPTION USING ERRCODE='23505',MESSAGE='Logical file slot already occupied'; END IF;
 INSERT INTO public.order_files(id,submission_id,file_sequence,storage_scope,original_file_name,mime_type,extension,size_bytes,original_bucket,original_object_path)
 VALUES(v_file,v.submission_id,v.logical_file_sequence,
  CASE WHEN s.order_type='registered' THEN 'registered'::public.storage_scope ELSE 'walk_in_temporary'::public.storage_scope END,
  v.original_file_name,v.declared_mime_type,v_ext,v.declared_size_bytes,v.bucket,v.object_path);
 UPDATE swiftpress_abandoned_drafts.writes SET logical_file_id=v_file,registration_observed_at=clock_timestamp() WHERE attempt_id=p_attempt_id;
 -- One winner advances this logical slot. Older accepted but unregistered
 -- attempts can never reappear after removal/replacement or a page reload.
 UPDATE swiftpress_abandoned_drafts.slots SET generation=gen_random_uuid()
  WHERE submission_id=v.submission_id AND file_sequence=v.logical_file_sequence;
 RETURN v_file;
END $function$;
SET LOCAL ROLE postgres;

REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF (SELECT value FROM photo_fence_meta) IS DISTINCT FROM (SELECT to_jsonb(p)-'prosrc' FROM pg_proc p WHERE oid='swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure)
 OR EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM photo_fence_members) UNION ALL (SELECT * FROM photo_fence_members EXCEPT SELECT * FROM pg_auth_members))
 OR (SELECT nspowner FROM pg_namespace WHERE nspname='swiftpress_abandoned_drafts')<>'swiftpress_function_owner'::regrole THEN RAISE EXCEPTION 'Managed Photo registration authority drift' USING ERRCODE='55000'; END IF;
END $post$;
COMMIT;
