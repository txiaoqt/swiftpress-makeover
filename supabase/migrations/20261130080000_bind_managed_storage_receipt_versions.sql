BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED additive correction. No Storage mutations, grants or model approval.
CREATE TEMP TABLE cp03a_receipt_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_receipt_members WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Receipt installation authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;

-- Pure comparison permits honest predicate tests without fabricated accepted writes.
CREATE FUNCTION swiftpress_abandoned_drafts.storage_receipt_matches(
 p_bucket text,p_path text,p_id uuid,p_version text,
 p_actual_bucket text,p_actual_path text,p_actual_id uuid,p_actual_version text)
 RETURNS boolean LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(p_bucket='order-files' AND p_path IS NOT NULL AND p_path<>''
  AND p_id IS NOT NULL AND p_version IS NOT NULL AND btrim(p_version)<>''
  AND p_actual_version IS NOT NULL AND btrim(p_actual_version)<>''
  AND p_actual_bucket=p_bucket AND p_actual_path=p_path AND p_actual_id=p_id AND p_actual_version=p_version,false)
$f$;
CREATE FUNCTION swiftpress_abandoned_drafts.assert_storage_receipt(p_attempt_id uuid) RETURNS void
 LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w record; o record;
BEGIN
 IF current_setting('transaction_isolation')<>'read committed' THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Current receipt adoption requires READ COMMITTED'; END IF;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND OR w.writer_phase IS DISTINCT FROM 'storage_accepted' OR w.storage_object_id IS NULL
  OR w.storage_version IS NULL OR btrim(w.storage_version)='' OR w.registration_blocked_at IS NOT NULL THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exact managed Storage receipt unavailable'; END IF;
 -- Serialize application reference changes using the existing identity lock.
 -- No Storage UPDATE grant/row-lock privilege is introduced. This does NOT
 -- serialize privileged Storage backend writers or establish writer finality.
 PERFORM swiftpress_abandoned_drafts.lock_object_references(ARRAY[w.object_path]);
 SELECT bucket_id,name,id,version INTO o FROM storage.objects WHERE bucket_id=w.bucket AND name=w.object_path;
 IF NOT FOUND OR NOT swiftpress_abandoned_drafts.storage_receipt_matches(
  w.bucket,w.object_path,w.storage_object_id,w.storage_version,o.bucket_id,o.name,o.id,o.version::text) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed Storage receipt identity or version changed'; END IF;
END $f$;

CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.register_upload(p_attempt_id uuid) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v record; s record; c record; o record; v_file uuid:=gen_random_uuid(); v_ext text;
BEGIN
 SELECT submission_id INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Managed upload unavailable'; END IF;
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(v.submission_id);
 SELECT * INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id FOR UPDATE;
 PERFORM swiftpress_abandoned_drafts.assert_storage_receipt(p_attempt_id);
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
 IF NOT FOUND OR o.version IS NULL OR o.version::text IS DISTINCT FROM v.storage_version OR o.metadata IS NULL OR v.logical_file_sequence>c.maximum_files OR v.declared_size_bytes>c.maximum_file_size_bytes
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
END $f$;
CREATE OR REPLACE FUNCTION public.find_managed_draft_preview(p_file_id uuid) RETURNS text
 LANGUAGE plpgsql VOLATILE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_path text; v_attempt uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT w.object_path,w.attempt_id INTO v_path,v_attempt FROM swiftpress_abandoned_drafts.writes w JOIN public.order_files f ON f.id=w.logical_file_id
  WHERE f.id=p_file_id AND f.deleted_at IS NULL AND f.order_id IS NULL AND w.managed AND w.writer='validator'
   AND w.writer_phase='storage_accepted' ORDER BY w.admitted_at,w.attempt_id LIMIT 1;
 IF v_attempt IS NOT NULL THEN PERFORM swiftpress_abandoned_drafts.assert_storage_receipt(v_attempt); END IF;
 RETURN v_path;
END $f$;
CREATE OR REPLACE FUNCTION public.cp03a_guard_managed_file_identity() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_attempt uuid;
BEGIN
 IF TG_OP='UPDATE' AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND logical_file_id=OLD.id) THEN
  -- Existing cancellation finalizers must not obtain a physical-delete list
  -- by first marking an uncertain managed file deleted. Preserve their other
  -- business behavior; fail the transaction before any Storage context escapes.
  IF OLD.deleted_at IS NULL AND NEW.deleted_at IS NOT NULL
   AND public.has_unresolved_draft_writes(OLD.submission_id,OLD.id) THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed deletion blocked by unresolved writer'; END IF;
  IF (NEW.id,NEW.submission_id,NEW.file_sequence,NEW.original_bucket,NEW.original_object_path)
   IS DISTINCT FROM (OLD.id,OLD.submission_id,OLD.file_sequence,OLD.original_bucket,OLD.original_object_path)
   OR (OLD.preview_object_path IS NOT NULL AND (NEW.preview_bucket,NEW.preview_object_path) IS DISTINCT FROM (OLD.preview_bucket,OLD.preview_object_path)) THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed file provenance is immutable'; END IF;
 END IF;
 IF NEW.original_object_path~'^(registered|walk-in)/[^/]+/[^/]+/[1-9][0-9]*/[^/]+$' THEN
  IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer IN ('registered_direct','guest_signed')
   AND submission_id=NEW.submission_id AND logical_file_sequence=NEW.file_sequence AND bucket=NEW.original_bucket
   AND object_path=NEW.original_object_path AND writer_phase='storage_accepted' AND (logical_file_id IS NULL OR logical_file_id=NEW.id)) THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed original provenance missing'; END IF;
 END IF;
 IF NEW.preview_object_path~'^validation-previews/registered/[^/]+/[^/]+/[^/]+\.pdf$' THEN
  IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer='validator'
   AND submission_id=NEW.submission_id AND logical_file_id=NEW.id AND bucket=NEW.preview_bucket
   AND object_path=NEW.preview_object_path AND writer_phase='storage_accepted') THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed preview provenance missing'; END IF;
 END IF;
 -- A managed original cannot adopt an untracked legacy preview either.
 IF NEW.preview_object_path IS NOT NULL AND EXISTS(
  SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed
   AND writer IN ('registered_direct','guest_signed') AND submission_id=NEW.submission_id
   AND bucket=NEW.original_bucket AND object_path=NEW.original_object_path
   AND (logical_file_id IS NULL OR logical_file_id=NEW.id))
  AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer='validator'
   AND submission_id=NEW.submission_id AND logical_file_id=NEW.id AND bucket=NEW.preview_bucket
   AND object_path=NEW.preview_object_path AND writer_phase='storage_accepted') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed preview receipt unavailable'; END IF;
 -- Check both original and preview at adoption, later updates and deferred
 -- transaction-end validation. The existing guard retains all ownership and
 -- immutable-provenance checks. Backend writers remain outside these locks.
 FOR v_attempt IN SELECT attempt_id FROM swiftpress_abandoned_drafts.writes
  WHERE managed AND ((writer IN ('registered_direct','guest_signed')
   AND submission_id=NEW.submission_id AND logical_file_sequence=NEW.file_sequence
   AND bucket=NEW.original_bucket AND object_path=NEW.original_object_path
   AND (logical_file_id IS NULL OR logical_file_id=NEW.id))
   OR (writer='validator' AND submission_id=NEW.submission_id AND logical_file_id=NEW.id
    AND bucket=NEW.preview_bucket AND object_path=NEW.preview_object_path))
  ORDER BY bucket,object_path
 LOOP PERFORM swiftpress_abandoned_drafts.assert_storage_receipt(v_attempt); END LOOP;
 RETURN NEW;
END $f$;

-- Late in-transaction application metadata changes must not escape adoption's
-- first check. READ COMMITTED sees intervening commits at these VOLATILE checks;
-- no isolation level or finality claim is silently changed by this migration.
REVOKE ALL ON FUNCTION swiftpress_abandoned_drafts.storage_receipt_matches(text,text,uuid,text,text,text,uuid,text),
 swiftpress_abandoned_drafts.assert_storage_receipt(uuid) FROM PUBLIC,anon,authenticated,service_role;
-- The restricted function owner grants temporary EXECUTE before RESET ROLE.
-- postgres owns order_files and creates its constraint trigger; non-inherited
-- SET-only membership does not authorize postgres to grant on this function.
GRANT EXECUTE ON FUNCTION public.cp03a_guard_managed_file_identity() TO postgres;
RESET ROLE;
CREATE CONSTRAINT TRIGGER cp03a_receipt_at_transaction_end AFTER INSERT OR UPDATE ON public.order_files
 DEFERRABLE INITIALLY DEFERRED FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_managed_file_identity();
SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.cp03a_guard_managed_file_identity() FROM postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_receipt_members)
 UNION ALL (SELECT * FROM cp03a_receipt_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE') THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Receipt security restoration failed'; END IF;
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE lifecycle_enabled OR eligibility_enabled OR deletion_enabled
  OR schedule_enabled OR writer_boundary_enabled OR identity_mapping_ready OR writer_model_accepted) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Receipt preparation must remain disabled'; END IF;
END $post$;
COMMIT;
