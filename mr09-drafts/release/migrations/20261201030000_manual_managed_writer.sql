-- PROVISIONAL, UNAPPLIED. Requires pinned CP through 20261130110000 and MR09
-- terminal authority. Extends the shared writer; no transport or deletion gate.
BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE mr09_writer_members ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members;
CREATE TEMP TABLE mr09_writer_schema ON COMMIT DROP AS SELECT nspacl FROM pg_namespace WHERE nspname='public';
DO $guard$ BEGIN
 IF current_user<>'postgres' OR to_regprocedure('swiftpress_manual.staff_scope(uuid)') IS NULL
  OR to_regprocedure('swiftpress_abandoned_drafts.issue_upload(uuid,jsonb,text,text,bigint)') IS NULL
  OR has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM mr09_writer_members WHERE roleid='swiftpress_function_owner'::regrole
   AND member='postgres'::regrole AND grantor='postgres'::regrole) THEN
  RAISE EXCEPTION 'Manual writer predecessor/installation authority differs' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT SELECT(original_file_name,mime_type,extension,size_bytes,validation_status,validation_message)
 ON public.order_files TO swiftpress_function_owner;
CREATE POLICY mr09_managed_file_insert ON public.order_files FOR INSERT TO swiftpress_function_owner
 WITH CHECK(storage_scope='walk_in_temporary' AND order_id IS NULL AND EXISTS(
  SELECT 1 FROM public.order_submissions s JOIN swiftpress_abandoned_drafts.writes w ON w.submission_id=s.id
  WHERE s.id=order_files.submission_id AND s.origin='staff_initiated' AND s.status='draft'
   AND s.configuration_locked_at IS NULL AND s.customer_id IS NULL AND s.guest_session_id IS NULL
   AND (public.is_branch_admin_for(s.branch_id) IS TRUE OR public.swiftpress_is_service_role_request())
   AND w.managed AND w.writer='manual_managed' AND w.writer_phase='storage_accepted'
   AND w.logical_file_sequence=order_files.file_sequence AND w.bucket=order_files.original_bucket
   AND w.object_path=order_files.original_object_path AND w.logical_file_id IS NULL));
CREATE POLICY mr09_managed_storage_read ON storage.objects FOR SELECT TO swiftpress_function_owner
 USING(bucket_id='order-files' AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
  JOIN public.order_submissions s ON s.id=w.submission_id
  WHERE s.origin='staff_initiated' AND w.managed AND w.storage_object_id=objects.id
   AND w.bucket=objects.bucket_id AND w.object_path=objects.name
   AND (public.is_branch_admin_for(s.branch_id) IS TRUE OR public.swiftpress_is_service_role_request())));
CREATE POLICY mr09_no_browser_manual_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO anon,authenticated
 WITH CHECK(bucket_id<>'order-files' OR name NOT LIKE 'manual/%');
CREATE POLICY mr09_no_browser_manual_select ON storage.objects AS RESTRICTIVE FOR SELECT TO anon,authenticated
 USING(bucket_id<>'order-files' OR name NOT LIKE 'manual/%');
CREATE POLICY mr09_no_browser_manual_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon,authenticated
 USING(bucket_id<>'order-files' OR name NOT LIKE 'manual/%')
 WITH CHECK(bucket_id<>'order-files' OR name NOT LIKE 'manual/%');
CREATE POLICY mr09_no_browser_manual_delete ON storage.objects AS RESTRICTIVE FOR DELETE TO anon,authenticated
 USING(bucket_id<>'order-files' OR name NOT LIKE 'manual/%');
SET LOCAL ROLE swiftpress_function_owner;
ALTER TABLE swiftpress_abandoned_drafts.writes DROP CONSTRAINT writes_writer_check;
ALTER TABLE swiftpress_abandoned_drafts.writes ADD CONSTRAINT writes_writer_check
 CHECK(writer IN ('registered_direct','guest_signed','validator','analyzer','processing','manual_managed'));
CREATE TABLE swiftpress_manual.intakes(
 attempt_id uuid PRIMARY KEY REFERENCES swiftpress_abandoned_drafts.writes(attempt_id),
 submission_id uuid NOT NULL REFERENCES public.order_submissions(id),
 actor_id uuid,
 capability_id uuid,
 admitted_at timestamptz NOT NULL DEFAULT clock_timestamp(),
 CHECK((actor_id IS NULL)<>(capability_id IS NULL))
);
ALTER TABLE swiftpress_manual.intakes ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_manual.intakes FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_manual.intakes TO swiftpress_function_owner USING(true) WITH CHECK(true);
CREATE TRIGGER immutable_intake BEFORE UPDATE OR DELETE ON swiftpress_manual.intakes
 FOR EACH ROW EXECUTE FUNCTION swiftpress_manual.immutable_terminal();
CREATE FUNCTION swiftpress_manual.upload_context(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s record; c record; seq integer;
BEGIN
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(p_submission_id);
 SELECT branch_id,service_code INTO s FROM public.order_submissions WHERE id=p_submission_id AND origin='staff_initiated';
 IF NOT FOUND THEN RAISE EXCEPTION 'Manual upload unavailable' USING ERRCODE='42501'; END IF;
 SELECT maximum_files,maximum_file_size_bytes,allowed_extensions,allowed_mime_types INTO c
  FROM public.public_service_catalog WHERE code=s.service_code AND allows_walk_in_orders;
 IF NOT FOUND THEN RAISE EXCEPTION 'Manual service unavailable' USING ERRCODE='55000'; END IF;
 SELECT n INTO seq FROM generate_series(1,c.maximum_files) n WHERE NOT EXISTS(
  SELECT 1 FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.file_sequence=n) ORDER BY n LIMIT 1;
 RETURN jsonb_build_object('submission_id',p_submission_id,'branch_id',s.branch_id,'service_code',s.service_code,
  'maximum_files',c.maximum_files,'maximum_file_size_bytes',c.maximum_file_size_bytes,
  'allowed_extensions',c.allowed_extensions,'allowed_mime_types',c.allowed_mime_types,
  'next_file_sequence',seq,'can_upload_more',seq IS NOT NULL,
  'next_storage_object_name',CASE WHEN seq IS NOT NULL THEN format('manual/%s/%s/%s',s.branch_id,p_submission_id,seq) END);
END $f$;
CREATE FUNCTION public.get_manual_upload_context(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE c jsonb;
BEGIN
 PERFORM swiftpress_manual.staff_scope(p_submission_id);
 c:=swiftpress_manual.upload_context(p_submission_id);
 RETURN c||jsonb_build_object('files',coalesce((SELECT jsonb_agg(jsonb_build_object(
  'id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,
  'mime_type',f.mime_type,'size_bytes',f.size_bytes,'validation_status',f.validation_status,
  'validation_message',f.validation_message) ORDER BY f.file_sequence)
  FROM public.order_files f WHERE f.submission_id=p_submission_id AND f.deleted_at IS NULL),'[]'::jsonb));
END $f$;
CREATE FUNCTION public.issue_manual_draft_upload(p_submission_id uuid,p_original_file_name text,p_mime_type text,p_size_bytes bigint)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE r jsonb;
BEGIN
 PERFORM swiftpress_manual.staff_scope(p_submission_id);
 r:=swiftpress_abandoned_drafts.issue_upload(p_submission_id,swiftpress_manual.upload_context(p_submission_id),p_original_file_name,p_mime_type,p_size_bytes);
 INSERT INTO swiftpress_manual.intakes(attempt_id,submission_id,actor_id)
 VALUES((r->>'attempt_id')::uuid,p_submission_id,public.current_profile_id());
 RETURN r;
END $f$;
CREATE FUNCTION public.register_managed_manual_draft_file(p_attempt_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s uuid; f uuid;
BEGIN
 SELECT submission_id INTO s FROM swiftpress_manual.intakes WHERE attempt_id=p_attempt_id;
 PERFORM swiftpress_manual.staff_scope(s);
 f:=swiftpress_abandoned_drafts.register_upload(p_attempt_id);
 RETURN jsonb_build_object('protocol',1,'submission_id',s,'file_id',f);
END $f$;
CREATE FUNCTION public.recover_managed_manual_draft_upload(p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE f uuid;
BEGIN
 PERFORM swiftpress_manual.staff_scope(p_submission_id);
 f:=swiftpress_abandoned_drafts.recover_upload(p_submission_id,swiftpress_manual.upload_context(p_submission_id));
 RETURN jsonb_build_object('protocol',1,'submission_id',p_submission_id,'file_id',f);
END $f$;
CREATE FUNCTION public.cancel_managed_manual_upload(p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE s uuid;
BEGIN SELECT submission_id INTO s FROM swiftpress_manual.intakes WHERE attempt_id=p_attempt_id;
 PERFORM swiftpress_manual.staff_scope(s); RETURN swiftpress_abandoned_drafts.cancel_upload(p_attempt_id); END $f$;
REVOKE ALL ON FUNCTION public.get_manual_upload_context(uuid),public.issue_manual_draft_upload(uuid,text,text,bigint),
 public.register_managed_manual_draft_file(uuid),public.recover_managed_manual_draft_upload(uuid),public.cancel_managed_manual_upload(uuid)
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.get_manual_upload_context(uuid),public.issue_manual_draft_upload(uuid,text,text,bigint),
 public.register_managed_manual_draft_file(uuid),public.recover_managed_manual_draft_upload(uuid),public.cancel_managed_manual_upload(uuid) TO authenticated;
-- Exact CP primitive extensions are appended below, guarded by their source
-- digests. Pricing, physical dispatch, receipt observation and finality stay CP.
-- GENERATED CP PRIMITIVES: exact pinned bodies with bounded admission changes.

-- Pinned source: supabase/migrations/20261130040000_prepare_exclusive_draft_writers.sql
DO $check$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.assert_upload_open(uuid)'::regprocedure) IS DISTINCT FROM '4a184776ce293a5d387b1f455c439e9c' THEN RAISE EXCEPTION 'Pinned CP primitive differs: swiftpress_abandoned_drafts.assert_upload_open' USING ERRCODE='55000'; END IF; END $check$;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.assert_upload_open(p_submission_id uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND writer_boundary_enabled AND identity_mapping_ready) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exclusive upload boundary is disabled'; END IF;
 PERFORM 1 FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id
  WHERE s.id=p_submission_id AND s.status='draft' AND s.configuration_locked_at IS NULL AND b.is_active
   AND ((s.order_type='registered' AND EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=s.customer_id AND p.role='customer' AND p.is_active))
    OR (s.origin='staff_initiated' AND s.order_type='walk_in' AND s.customer_id IS NULL AND s.guest_session_id IS NULL AND s.branch_locked_at IS NOT NULL AND s.service_code IN ('bw_print','colored_print','book_binding','photo_print'))
    OR (s.origin='customer_initiated' AND s.order_type='walk_in' AND s.expires_at>clock_timestamp()
    AND EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.id=s.guest_session_id AND g.sanitized_at IS NULL
     AND ((g.status='open' AND g.submission_expires_at>clock_timestamp())
      OR (g.status='anchored' AND g.fallback_expires_at>clock_timestamp()))))) FOR UPDATE OF s;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=p_submission_id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=p_submission_id
   AND (abandoned_at IS NOT NULL OR (automatic_armed AND swiftpress_abandoned_drafts.lifecycle_enabled() AND disconnect_after<=clock_timestamp())))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM swiftpress_manual.terminals WHERE submission_id=p_submission_id) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Write admission closed'; END IF;
END $f$;

-- Pinned source: supabase/migrations/20261130040000_prepare_exclusive_draft_writers.sql
DO $check$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.issue_upload(uuid,jsonb,text,text,bigint)'::regprocedure) IS DISTINCT FROM '310976392cb47614ceaf73f1fe70b738' THEN RAISE EXCEPTION 'Pinned CP primitive differs: swiftpress_abandoned_drafts.issue_upload' USING ERRCODE='55000'; END IF; END $check$;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.issue_upload(p_submission_id uuid,p_context jsonb,
 p_name text,p_mime text,p_size bigint) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_attempt uuid:=gen_random_uuid(); v_secret text:=replace(gen_random_uuid()::text||gen_random_uuid()::text,'-','');
 v_path text; v_seq integer; v_ext text; v_writer text; v_slot uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(p_submission_id);
 IF p_context->>'submission_id' IS DISTINCT FROM p_submission_id::text OR p_context->>'can_upload_more' IS DISTINCT FROM 'true'
  OR p_context->>'next_file_sequence' IS NULL OR p_context->>'next_storage_object_name' IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='No upload slot is available'; END IF;
 IF p_name IS NULL OR p_name='' OR p_name<>btrim(p_name) OR strpos(p_name,'/')>0 OR strpos(p_name,E'\\')>0 OR p_name!~'^.+\.[^.]+$'
  OR p_mime IS NULL OR p_size IS NULL OR p_size<1 OR p_size>(p_context->>'maximum_file_size_bytes')::bigint THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid managed file declaration'; END IF;
 v_ext:=lower(regexp_replace(p_name,'^.*\.',''));
 IF NOT ((p_context->'allowed_extensions') ? v_ext) OR NOT ((p_context->'allowed_mime_types') ? p_mime) THEN
  RAISE EXCEPTION USING ERRCODE='23514',MESSAGE='File does not meet service rules'; END IF;
 v_seq:=(p_context->>'next_file_sequence')::integer;
 INSERT INTO swiftpress_abandoned_drafts.slots(submission_id,file_sequence) VALUES(p_submission_id,v_seq) ON CONFLICT DO NOTHING;
 SELECT generation INTO v_slot FROM swiftpress_abandoned_drafts.slots WHERE submission_id=p_submission_id AND file_sequence=v_seq;
 v_path:=(p_context->>'next_storage_object_name')||'/'||v_attempt::text;
 SELECT CASE WHEN order_type='registered' THEN 'registered_direct' WHEN origin='staff_initiated' THEN 'manual_managed' ELSE 'guest_signed' END INTO v_writer
  FROM public.order_submissions WHERE id=p_submission_id;
 INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_sequence,bucket,object_path,writer,
  managed,slot_generation,ticket_digest,writer_phase,original_file_name,declared_mime_type,declared_size_bytes)
 VALUES(v_attempt,p_submission_id,v_seq,'order-files',v_path,v_writer,true,v_slot,sha256(convert_to(v_secret,'UTF8')),
  'prepared',p_name,p_mime,p_size);
 RETURN jsonb_build_object('protocol',1,'attempt_id',v_attempt,'ticket',v_secret,'path',v_path,'size_bytes',p_size,'mime_type',p_mime);
END $f$;

-- Pinned source: supabase/migrations/20261130080000_bind_managed_storage_receipt_versions.sql
DO $check$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='public.cp03a_guard_managed_file_identity()'::regprocedure) IS DISTINCT FROM 'fbc1048850411cd5038fae74bbe158a2' THEN RAISE EXCEPTION 'Pinned CP primitive differs: public.cp03a_guard_managed_file_identity' USING ERRCODE='55000'; END IF; END $check$;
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
 IF NEW.original_object_path~'^(registered|walk-in|manual)/[^/]+/[^/]+/[1-9][0-9]*/[^/]+$' THEN
  IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND writer IN ('registered_direct','guest_signed','manual_managed')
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
   AND writer IN ('registered_direct','guest_signed','manual_managed') AND submission_id=NEW.submission_id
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
  WHERE managed AND ((writer IN ('registered_direct','guest_signed','manual_managed')
   AND submission_id=NEW.submission_id AND logical_file_sequence=NEW.file_sequence
   AND bucket=NEW.original_bucket AND object_path=NEW.original_object_path
   AND (logical_file_id IS NULL OR logical_file_id=NEW.id))
   OR (writer='validator' AND submission_id=NEW.submission_id AND logical_file_id=NEW.id
    AND bucket=NEW.preview_bucket AND object_path=NEW.preview_object_path))
  ORDER BY bucket,object_path
 LOOP PERFORM swiftpress_abandoned_drafts.assert_storage_receipt(v_attempt); END LOOP;
 RETURN NEW;
END $f$;

-- Pinned source: supabase/migrations/20261130040000_prepare_exclusive_draft_writers.sql
DO $check$ BEGIN IF (SELECT md5(replace(prosrc,E'\r\n',E'\n')) FROM pg_proc WHERE oid='swiftpress_abandoned_drafts.recover_upload(uuid,jsonb)'::regprocedure) IS DISTINCT FROM 'f45e666d9a96391eaf2f83aa0d0be041' THEN RAISE EXCEPTION 'Pinned CP primitive differs: swiftpress_abandoned_drafts.recover_upload' USING ERRCODE='55000'; END IF; END $check$;
CREATE OR REPLACE FUNCTION swiftpress_abandoned_drafts.recover_upload(p_submission_id uuid,p_context jsonb) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_attempt uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(p_submission_id);
 IF p_context->>'submission_id' IS DISTINCT FROM p_submission_id::text OR p_context->>'can_upload_more' IS DISTINCT FROM 'true' THEN RETURN NULL; END IF;
 SELECT w.attempt_id INTO v_attempt FROM swiftpress_abandoned_drafts.writes w
  JOIN swiftpress_abandoned_drafts.slots sl ON sl.submission_id=w.submission_id AND sl.file_sequence=w.logical_file_sequence AND sl.generation=w.slot_generation
  WHERE w.submission_id=p_submission_id AND w.managed AND w.registration_blocked_at IS NULL
  AND writer IN ('registered_direct','guest_signed','manual_managed') AND writer_phase='storage_accepted' AND logical_file_id IS NULL
  AND w.logical_file_sequence=(p_context->>'next_file_sequence')::integer ORDER BY w.admitted_at,w.attempt_id LIMIT 1;
 IF v_attempt IS NULL THEN RETURN NULL; END IF;
 -- Recovery uses a durable exclusive receipt; it NEVER lists Storage or
 -- infers completion from an object which happens to be present.
 RETURN swiftpress_abandoned_drafts.register_upload(v_attempt);
END $f$;

RESET ROLE;
SET LOCAL ROLE swiftpress_function_owner;
REVOKE ALL ON TABLE swiftpress_manual.intakes FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_manual FROM PUBLIC,anon,authenticated,service_role;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS((SELECT * FROM mr09_writer_members EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members) UNION ALL (SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_auth_members EXCEPT SELECT * FROM mr09_writer_members)) OR EXISTS(SELECT nspacl FROM mr09_writer_schema EXCEPT SELECT nspacl FROM pg_namespace WHERE nspname='public') THEN RAISE EXCEPTION 'Manual writer temporary authority restoration failed' USING ERRCODE='55000'; END IF;
END $verify$;
NOTIFY pgrst,'reload schema';
COMMIT;
