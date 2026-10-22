BEGIN;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
-- UNAPPLIED. Security review and isolated replay approval required.
-- No dependence on original CP03 130000. No activation or role creation.
-- The transport lives in the EXISTING Python service, never a Vercel body proxy.
CREATE TEMP TABLE cp03a_writer_memberships ON COMMIT DROP AS
 SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
 WHERE roleid='swiftpress_function_owner'::regrole;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE')
  OR EXISTS(SELECT 1 FROM cp03a_writer_memberships WHERE member='postgres'::regrole AND grantor='postgres'::regrole)
  OR NOT EXISTS(SELECT 1 FROM pg_catalog.pg_roles WHERE rolname='swiftpress_function_owner'
   AND NOT rolcanlogin AND NOT rolinherit AND NOT rolsuper AND NOT rolbypassrls AND NOT rolcreaterole
   AND NOT rolcreatedb AND NOT rolreplication) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exclusive writer installation authority requires review'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
GRANT SELECT(branch_id,expires_at) ON public.order_submissions TO swiftpress_function_owner;
GRANT SELECT(version) ON storage.objects TO swiftpress_function_owner;
GRANT SELECT(id,role,is_active) ON public.profiles TO swiftpress_function_owner;
CREATE POLICY cp03a_active_writer_customer ON public.profiles FOR SELECT TO swiftpress_function_owner
 USING(public.swiftpress_is_service_role_request() AND role='customer' AND is_active);
-- New namespaces are never browser-writeable, even if another permissive
-- policy admits the parent prefix. Existing four-segment paths are unchanged.
CREATE POLICY cp03a_no_browser_attempt_insert ON storage.objects AS RESTRICTIVE FOR INSERT TO anon,authenticated
 WITH CHECK(bucket_id<>'order-files' OR NOT(name~'^(registered|walk-in)/[^/]+/[^/]+/[1-9][0-9]*/[^/]+$'
  OR name~'^validation-previews/registered/[^/]+/[^/]+/[^/]+\.pdf$'));
CREATE POLICY cp03a_no_browser_attempt_update ON storage.objects AS RESTRICTIVE FOR UPDATE TO anon,authenticated
 USING(bucket_id<>'order-files' OR NOT(name~'^(registered|walk-in)/[^/]+/[^/]+/[1-9][0-9]*/[^/]+$'
  OR name~'^validation-previews/registered/[^/]+/[^/]+/[^/]+\.pdf$'))
 WITH CHECK(bucket_id<>'order-files' OR NOT(name~'^(registered|walk-in)/[^/]+/[^/]+/[1-9][0-9]*/[^/]+$'
  OR name~'^validation-previews/registered/[^/]+/[^/]+/[^/]+\.pdf$'));
SET LOCAL ROLE swiftpress_function_owner;
CREATE TABLE swiftpress_abandoned_drafts.slots (
 submission_id uuid NOT NULL REFERENCES public.order_submissions(id),
 file_sequence integer NOT NULL CHECK(file_sequence>0),
 generation uuid NOT NULL DEFAULT gen_random_uuid(),
 PRIMARY KEY(submission_id,file_sequence)
);
ALTER TABLE swiftpress_abandoned_drafts.slots ENABLE ROW LEVEL SECURITY;
ALTER TABLE swiftpress_abandoned_drafts.slots FORCE ROW LEVEL SECURITY;
CREATE POLICY owner_only ON swiftpress_abandoned_drafts.slots TO swiftpress_function_owner USING(true) WITH CHECK(true);
ALTER TABLE swiftpress_abandoned_drafts.coordinator
 ADD COLUMN writer_boundary_enabled boolean NOT NULL DEFAULT false,
 ADD COLUMN identity_mapping_ready boolean NOT NULL DEFAULT false,
 ADD COLUMN writer_model_accepted boolean NOT NULL DEFAULT false,
 ADD COLUMN writer_model_image_digest text,
 ADD COLUMN writer_model_reference text,
 ADD COLUMN last_receipt_attempt uuid,
 ADD COLUMN last_capability_attempt uuid,
 ADD CHECK(NOT writer_model_accepted OR (identity_mapping_ready AND writer_model_image_digest IS NOT NULL
  AND writer_model_image_digest~'^sha256:[0-9a-f]{64}$' AND writer_model_reference IS NOT NULL
  AND length(btrim(writer_model_reference)) BETWEEN 1 AND 80)),
 ADD CHECK(NOT writer_boundary_enabled OR (identity_mapping_ready AND lifecycle_enabled));
ALTER TABLE swiftpress_abandoned_drafts.writes
 ADD COLUMN managed boolean NOT NULL DEFAULT false,
 ADD COLUMN slot_generation uuid,
 ADD COLUMN registration_blocked_at timestamptz,
 ADD COLUMN ticket_digest bytea,
 ADD COLUMN writer_generation uuid,
 ADD COLUMN writer_phase text CHECK(writer_phase IN ('prepared','receiving','storage_started','storage_accepted','uncertain','no_write')),
 ADD COLUMN original_file_name text,
 ADD COLUMN declared_mime_type text,
 ADD COLUMN declared_size_bytes bigint CHECK(declared_size_bytes>0),
 ADD COLUMN storage_accepted_at timestamptz,
 ADD COLUMN storage_object_id uuid,
 ADD COLUMN storage_version text,
 ADD COLUMN storage_model_digest text,
 ADD COLUMN writer_closed_at timestamptz,
 ADD COLUMN last_presence_at timestamptz,
 ADD COLUMN capability_resolved_at timestamptz,
 ADD CHECK(NOT managed OR (ticket_digest IS NOT NULL AND writer_phase IS NOT NULL AND logical_file_sequence IS NOT NULL AND slot_generation IS NOT NULL));
CREATE INDEX cp03a_managed_logical_slot ON swiftpress_abandoned_drafts.writes(submission_id,logical_file_sequence,attempt_id)
 WHERE managed;
CREATE INDEX cp03a_managed_receipts ON swiftpress_abandoned_drafts.writes(attempt_id)
 WHERE managed AND writer_phase IN ('storage_accepted','no_write') AND state='uncertain';
CREATE INDEX cp03a_managed_capabilities ON swiftpress_abandoned_drafts.writes(attempt_id)
 WHERE managed AND writer_phase IN ('prepared','receiving') AND state='uncertain';
CREATE INDEX cp03a_managed_recovery ON swiftpress_abandoned_drafts.writes(submission_id,logical_file_sequence,admitted_at,attempt_id)
 WHERE managed AND writer_phase='storage_accepted' AND logical_file_id IS NULL AND registration_blocked_at IS NULL;

-- Acceptance is revocable: durable receipts do not outlive withdrawal/change
-- of the reviewed model. Metadata absence is allowed only for idempotent
-- cleanup; it never creates a receipt or proves physical absence here.
CREATE FUNCTION swiftpress_abandoned_drafts.managed_model_current(p_attempt_id uuid) RETURNS boolean
 LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
  JOIN swiftpress_abandoned_drafts.coordinator c ON c.singleton
  WHERE w.attempt_id=p_attempt_id AND w.managed AND c.writer_model_accepted AND c.identity_mapping_ready
   AND w.writer_generation IS NOT NULL AND w.writer_closed_at IS NOT NULL AND w.capability_resolved_at IS NOT NULL
   AND w.finality_reference='exclusive-writer:'||c.writer_model_image_digest||':'||c.writer_model_reference
   AND ((w.writer_phase='no_write' AND w.state='retired' AND NOT EXISTS(
     SELECT 1 FROM storage.objects WHERE bucket_id=w.bucket AND name=w.object_path))
    OR (w.writer_phase='storage_accepted' AND w.state='resolved' AND w.storage_object_id IS NOT NULL
     AND w.storage_model_digest=c.writer_model_image_digest
     AND NOT EXISTS(SELECT 1 FROM storage.objects o WHERE o.bucket_id=w.bucket AND o.name=w.object_path
      AND (o.id IS DISTINCT FROM w.storage_object_id OR o.version IS DISTINCT FROM w.storage_version)))))
 $f$;

CREATE OR REPLACE FUNCTION public.has_unresolved_draft_writes(p_submission_id uuid,p_file_id uuid)
 RETURNS boolean LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_submission_id IS NULL OR p_file_id IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Exact file identity required'; END IF;
 IF NOT EXISTS(SELECT 1 FROM public.order_files WHERE id=p_file_id AND submission_id=p_submission_id) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='File identity unavailable'; END IF;
 -- Revalidate current model approval and exact metadata version for every
 -- managed attempt in this logical slot, including independent removal paths.
 -- Revoking/changing approval must stop use of an older resolved receipt.
 IF EXISTS(SELECT 1 FROM public.order_files f JOIN swiftpress_abandoned_drafts.writes w
  ON w.submission_id=f.submission_id AND (w.logical_file_id=f.id OR w.logical_file_sequence=f.file_sequence)
  WHERE f.id=p_file_id AND w.managed AND NOT swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)) THEN
  RETURN true; END IF;
 -- This is ONLY an additional exclusion for independent legacy removal paths.
 -- False is not CP03A deletion authority, writer proof, or a cleanup claim.
 -- Resolve each exact physical identity of THIS file. Other files and session
 -- existence supply no evidence either way. Missing legacy evidence fails
 -- closed. No public API currently manufactures the finality proof below.
 RETURN EXISTS(
  SELECT 1 FROM public.order_files f
  CROSS JOIN LATERAL (VALUES(f.original_bucket,f.original_object_path),
   (f.preview_bucket,f.preview_object_path)) obj(bucket,path)
  WHERE f.id=p_file_id AND f.submission_id=p_submission_id AND obj.path IS NOT NULL
   AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
    WHERE w.submission_id=p_submission_id AND w.bucket=obj.bucket AND w.object_path=obj.path
     AND w.state IN ('resolved','retired') AND w.admission_closed_at IS NOT NULL
     AND w.finality_verified_at>=w.admission_closed_at AND w.finality_reference IS NOT NULL)
 ) OR EXISTS(SELECT 1 FROM public.order_files f JOIN swiftpress_abandoned_drafts.writes w
   ON w.submission_id=f.submission_id
  WHERE f.id=p_file_id AND (w.logical_file_id=f.id OR w.logical_file_sequence=f.file_sequence
   OR (w.bucket='order-files' AND w.object_path='validation-previews/registered/'||f.submission_id::text||'/'||f.id::text||'.pdf'))
   AND (w.state NOT IN ('resolved','retired') OR w.admission_closed_at IS NULL
    OR w.finality_verified_at IS NULL OR w.finality_verified_at<w.admission_closed_at OR w.finality_reference IS NULL)
 ) OR EXISTS(SELECT 1 FROM public.order_files f WHERE f.id=p_file_id
  AND (f.original_bucket IS NULL OR f.original_object_path IS NULL));
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.assert_upload_open(p_submission_id uuid) RETURNS void
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
BEGIN
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE singleton AND writer_boundary_enabled AND identity_mapping_ready) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exclusive upload boundary is disabled'; END IF;
 PERFORM 1 FROM public.order_submissions s JOIN public.branches b ON b.id=s.branch_id
  WHERE s.id=p_submission_id AND s.status='draft' AND s.configuration_locked_at IS NULL AND b.is_active
   AND ((s.order_type='registered' AND EXISTS(SELECT 1 FROM public.profiles p WHERE p.id=s.customer_id AND p.role='customer' AND p.is_active))
    OR (s.order_type='walk_in' AND s.expires_at>clock_timestamp()
    AND EXISTS(SELECT 1 FROM public.guest_sessions g WHERE g.id=s.guest_session_id AND g.sanitized_at IS NULL
     AND ((g.status='open' AND g.submission_expires_at>clock_timestamp())
      OR (g.status='anchored' AND g.fallback_expires_at>clock_timestamp()))))) FOR UPDATE OF s;
 IF NOT FOUND OR EXISTS(SELECT 1 FROM public.orders WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.payments WHERE submission_id=p_submission_id)
  OR EXISTS(SELECT 1 FROM public.order_files WHERE submission_id=p_submission_id AND order_id IS NOT NULL)
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=p_submission_id
   AND (abandoned_at IS NOT NULL OR (automatic_armed AND swiftpress_abandoned_drafts.lifecycle_enabled() AND disconnect_after<=clock_timestamp())))
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.cleanup_queue WHERE submission_id=p_submission_id) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Write admission closed'; END IF;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.issue_upload(p_submission_id uuid,p_context jsonb,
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
 SELECT CASE WHEN order_type='registered' THEN 'registered_direct' ELSE 'guest_signed' END INTO v_writer
  FROM public.order_submissions WHERE id=p_submission_id;
 INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_sequence,bucket,object_path,writer,
  managed,slot_generation,ticket_digest,writer_phase,original_file_name,declared_mime_type,declared_size_bytes)
 VALUES(v_attempt,p_submission_id,v_seq,'order-files',v_path,v_writer,true,v_slot,sha256(convert_to(v_secret,'UTF8')),
  'prepared',p_name,p_mime,p_size);
 RETURN jsonb_build_object('protocol',1,'attempt_id',v_attempt,'ticket',v_secret,'path',v_path,'size_bytes',p_size,'mime_type',p_mime);
END $f$;

-- Registration consumes the immutable ledger mapping, not a browser path or
-- browser-reported Storage owner. The issuer already bound customer/Guest and
-- logical slot; only the exclusive service can record Storage acceptance.
CREATE FUNCTION swiftpress_abandoned_drafts.register_upload(p_attempt_id uuid) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v record; s record; c record; o record; v_file uuid:=gen_random_uuid(); v_ext text;
BEGIN
 SELECT submission_id INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='P0002',MESSAGE='Managed upload unavailable'; END IF;
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(v.submission_id);
 SELECT * INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id FOR UPDATE;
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
 SELECT id,metadata INTO o FROM storage.objects WHERE id=v.storage_object_id AND bucket_id=v.bucket AND name=v.object_path;
 v_ext:=lower(regexp_replace(v.original_file_name,'^.*\.',''));
 IF NOT FOUND OR o.metadata IS NULL OR v.logical_file_sequence>c.maximum_files OR v.declared_size_bytes>c.maximum_file_size_bytes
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
CREATE FUNCTION public.register_managed_registered_draft_file(p_attempt_id uuid) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer();
BEGIN
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id
  WHERE w.attempt_id=p_attempt_id AND w.managed AND s.order_type='registered' AND s.customer_id=v_customer) THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned managed attempt required'; END IF;
 RETURN swiftpress_abandoned_drafts.register_upload(p_attempt_id);
END $f$;
CREATE FUNCTION public.register_managed_guest_draft_file(p_session_id uuid,p_access_token text,p_attempt_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_context jsonb; v_file uuid; v_submission uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 v_context:=public.validate_guest_access_token(p_session_id,p_access_token);
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id
  WHERE w.attempt_id=p_attempt_id AND w.managed AND s.order_type='walk_in' AND s.guest_session_id=p_session_id
   AND s.branch_id=(v_context->>'branch_id')::uuid) THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned managed Guest attempt required'; END IF;
 v_file:=swiftpress_abandoned_drafts.register_upload(p_attempt_id);
 SELECT submission_id INTO v_submission FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id;
 RETURN jsonb_build_object('file_id',v_file,'submission_id',v_submission);
END $f$;

RESET ROLE;
CREATE POLICY cp03a_managed_registration_storage ON storage.objects FOR SELECT TO swiftpress_function_owner
 USING(bucket_id='order-files' AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
  JOIN public.order_submissions s ON s.id=w.submission_id WHERE w.managed AND w.storage_object_id=objects.id
   AND w.object_path=objects.name AND w.writer_phase='storage_accepted' AND s.customer_id=public.current_profile_id()));
CREATE POLICY cp03a_managed_file_registration ON public.order_files FOR INSERT TO swiftpress_function_owner
 WITH CHECK(order_id IS NULL AND deleted_at IS NULL AND validation_status='pending' AND original_bucket='order-files'
  AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id
   WHERE w.managed AND w.writer_phase='storage_accepted' AND w.logical_file_id IS NULL
    AND w.submission_id=order_files.submission_id AND w.object_path=order_files.original_object_path
    AND w.logical_file_sequence=order_files.file_sequence AND w.original_file_name=order_files.original_file_name
    AND w.declared_size_bytes=order_files.size_bytes AND w.declared_mime_type=order_files.mime_type
    AND ((s.order_type='registered' AND s.customer_id=public.current_profile_id() AND order_files.storage_scope='registered')
     OR (s.order_type='walk_in' AND public.swiftpress_is_service_role_request() AND order_files.storage_scope='walk_in_temporary'))));
SET LOCAL ROLE swiftpress_function_owner;

CREATE FUNCTION public.issue_registered_draft_upload(p_submission_id uuid,p_original_file_name text,p_mime_type text,p_size_bytes bigint)
 RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer(); v_context jsonb;
BEGIN
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer AND order_type='registered' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned draft required'; END IF;
 PERFORM public.open_registered_draft_session(p_submission_id);
 v_context:=public.get_registered_customer_upload_context(p_submission_id);
 RETURN swiftpress_abandoned_drafts.issue_upload(p_submission_id,v_context,p_original_file_name,p_mime_type,p_size_bytes);
END $f$;
CREATE FUNCTION public.issue_guest_draft_upload(p_session_id uuid,p_access_token text,p_submission_id uuid,
 p_original_file_name text,p_mime_type text,p_size_bytes bigint) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_context jsonb;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 -- Lock first, then obtain current Guest credentials, expiration and slot.
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND guest_session_id=p_session_id FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned Guest draft required'; END IF;
 v_context:=public.get_guest_upload_context(p_session_id,p_access_token,p_submission_id);
 RETURN swiftpress_abandoned_drafts.issue_upload(p_submission_id,v_context,p_original_file_name,p_mime_type,p_size_bytes);
END $f$;

CREATE FUNCTION public.claim_managed_draft_write(p_attempt_id uuid,p_ticket text) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v record; v_generation uuid:=gen_random_uuid();
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 IF p_attempt_id IS NULL OR p_ticket IS NULL OR p_ticket!~'^[0-9a-f]{64}$' THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Invalid writer ticket'; END IF;
 SELECT submission_id INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Invalid writer ticket'; END IF;
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(v.submission_id);
 SELECT * INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id FOR UPDATE;
 IF v.writer_phase<>'prepared' OR v.ticket_digest IS DISTINCT FROM sha256(convert_to(p_ticket,'UTF8')) THEN
  RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Writer ticket unavailable or consumed'; END IF;
 IF v.registration_blocked_at IS NOT NULL OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots
  WHERE submission_id=v.submission_id AND file_sequence=v.logical_file_sequence AND generation=v.slot_generation) THEN
  RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Stale logical file generation'; END IF;
 UPDATE swiftpress_abandoned_drafts.writes SET writer_phase='receiving',writer_generation=v_generation,
  capability_resolved_at=clock_timestamp(),admission_closed_at=clock_timestamp() WHERE attempt_id=p_attempt_id;
 PERFORM public.renew_managed_draft_writer_presence(p_attempt_id,v_generation);
 RETURN jsonb_build_object('protocol',1,'attempt_id',v.attempt_id,'generation',v_generation,'bucket',v.bucket,
  'path',v.object_path,'size_bytes',v.declared_size_bytes,'mime_type',v.declared_mime_type);
END $f$;

CREATE FUNCTION public.renew_managed_draft_writer_presence(p_attempt_id uuid,p_generation uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w record; v_now timestamptz:=clock_timestamp();
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT submission_id INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Writer presence unavailable'; END IF;
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(w.submission_id);
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed FOR UPDATE;
 IF p_generation IS NULL OR w.writer_generation IS DISTINCT FROM p_generation OR w.writer_phase NOT IN ('receiving','storage_started') THEN
  RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Stale writer presence'; END IF;
 IF w.last_presence_at IS NOT NULL AND w.last_presence_at>v_now-interval '4 minutes' THEN RETURN true; END IF;
 UPDATE swiftpress_abandoned_drafts.writes SET last_presence_at=v_now WHERE attempt_id=p_attempt_id;
 -- Actual byte-transfer activity is server-observed presence. The approved
 -- Registered 15-minute grace is unchanged. Guest 30m/72h expiry is NOT extended.
 UPDATE swiftpress_abandoned_drafts.sessions SET disconnect_after=greatest(disconnect_after,v_now+interval '15 minutes')
  WHERE submission_id=w.submission_id AND abandoned_at IS NULL;
 RETURN true;
END $f$;

CREATE FUNCTION public.start_managed_draft_storage_write(p_attempt_id uuid,p_generation uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_submission uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT submission_id INTO v_submission FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(v_submission);
 UPDATE swiftpress_abandoned_drafts.writes SET writer_phase='storage_started',
  storage_model_digest=(SELECT writer_model_image_digest FROM swiftpress_abandoned_drafts.coordinator WHERE singleton)
  WHERE attempt_id=p_attempt_id AND writer_generation=p_generation AND writer_phase='receiving' AND registration_blocked_at IS NULL
   AND EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots sl WHERE sl.submission_id=writes.submission_id
    AND sl.file_sequence=writes.logical_file_sequence AND sl.generation=writes.slot_generation);
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Storage writer already started or closed'; END IF;
 RETURN true;
END $f$;

-- Not a browser completion callback. This consumes the exclusive service's
-- one-request receipt AND exact current Storage identity/version AND a human-
-- accepted, pinned provider/writer/RLS model. No production acceptance seeded.
-- Model acceptance requires isolated interruption/concurrency verification;
-- merely finding the image tag or running mocks is explicitly insufficient.
CREATE FUNCTION swiftpress_abandoned_drafts.settle_managed_write(p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w record; c record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT writer_model_image_digest,writer_model_reference INTO c FROM swiftpress_abandoned_drafts.coordinator
  WHERE singleton AND writer_model_accepted AND identity_mapping_ready;
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed FOR UPDATE;
 IF NOT FOUND OR w.writer_phase NOT IN ('storage_accepted','no_write') OR w.writer_generation IS NULL OR w.writer_closed_at IS NULL
  OR w.capability_resolved_at IS NULL OR w.admission_closed_at IS NULL
 THEN RETURN false; END IF;
 IF w.writer_phase='storage_accepted' AND (w.storage_model_digest IS NULL OR w.storage_model_digest IS DISTINCT FROM c.writer_model_image_digest
  OR w.storage_accepted_at IS NULL OR w.storage_accepted_at<w.admission_closed_at
  OR NOT EXISTS(SELECT 1 FROM storage.objects WHERE id=w.storage_object_id AND bucket_id=w.bucket
   AND name=w.object_path AND version IS NOT DISTINCT FROM w.storage_version)) THEN RETURN false; END IF;
 IF w.writer_phase='no_write' AND (w.storage_object_id IS NOT NULL OR EXISTS(SELECT 1 FROM storage.objects
  WHERE bucket_id=w.bucket AND name=w.object_path)) THEN RETURN false; END IF;
 UPDATE swiftpress_abandoned_drafts.writes SET state=CASE WHEN w.writer_phase='no_write' THEN 'retired' ELSE 'resolved' END,finality_verified_at=clock_timestamp(),
  finality_reference='exclusive-writer:'||c.writer_model_image_digest||':'||c.writer_model_reference WHERE attempt_id=p_attempt_id;
 RETURN true;
END $f$;

CREATE FUNCTION public.observe_managed_draft_write(p_attempt_id uuid,p_generation uuid,p_outcome text,p_storage_object_id uuid DEFAULT NULL)
 RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v record; v_version text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT * INTO v FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed FOR UPDATE;
 IF NOT FOUND OR p_generation IS NULL OR v.writer_generation IS DISTINCT FROM p_generation THEN
  RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Stale writer generation'; END IF;
 IF p_outcome NOT IN ('accepted','uncertain','not_started') OR p_outcome IS NULL THEN
  RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid writer observation'; END IF;
 IF v.writer_phase='storage_accepted' AND p_outcome='accepted' AND v.storage_object_id=p_storage_object_id THEN RETURN true; END IF;
 IF p_outcome='not_started' AND v.writer_phase='receiving' THEN
  UPDATE swiftpress_abandoned_drafts.writes SET writer_phase='no_write',writer_closed_at=clock_timestamp()
   WHERE attempt_id=p_attempt_id;
 ELSIF p_outcome='accepted' AND v.writer_phase='storage_started' AND p_storage_object_id IS NOT NULL THEN
  SELECT version INTO v_version FROM storage.objects WHERE id=p_storage_object_id AND bucket_id=v.bucket AND name=v.object_path;
  IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Storage receipt identity unavailable'; END IF;
  UPDATE swiftpress_abandoned_drafts.writes SET writer_phase='storage_accepted',storage_accepted_at=clock_timestamp(),
   storage_object_id=p_storage_object_id,storage_version=v_version,writer_closed_at=clock_timestamp() WHERE attempt_id=p_attempt_id;
 ELSIF p_outcome='uncertain' AND v.writer_phase IN ('receiving','storage_started','uncertain') THEN
  UPDATE swiftpress_abandoned_drafts.writes SET writer_phase='uncertain' WHERE attempt_id=p_attempt_id;
 ELSE RAISE EXCEPTION USING ERRCODE='PT409',MESSAGE='Writer observation conflicts with durable phase'; END IF;
 -- Receipt alone cannot resolve finality. This is false with every default
 -- configuration; no acceptance/provisioning RPC is exposed to application.
 IF p_outcome IN ('accepted','not_started') THEN PERFORM swiftpress_abandoned_drafts.settle_managed_write(p_attempt_id); END IF;
 RETURN true;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.cancel_upload(p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w record;
BEGIN
 SELECT submission_id INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RETURN false; END IF;
 PERFORM 1 FROM public.order_submissions WHERE id=w.submission_id FOR UPDATE;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id FOR UPDATE;
 IF w.logical_file_id IS NOT NULL THEN RETURN false; END IF;
 UPDATE swiftpress_abandoned_drafts.writes SET registration_blocked_at=coalesce(registration_blocked_at,clock_timestamp()),
  writer_phase=CASE WHEN writer_phase IN ('prepared','receiving') THEN 'no_write' ELSE writer_phase END,
  writer_generation=CASE WHEN writer_phase IN ('prepared','receiving') THEN coalesce(writer_generation,gen_random_uuid()) ELSE writer_generation END,
  writer_closed_at=CASE WHEN writer_phase IN ('prepared','receiving') THEN coalesce(writer_closed_at,clock_timestamp()) ELSE writer_closed_at END,
  admission_closed_at=coalesce(admission_closed_at,clock_timestamp()),capability_resolved_at=coalesce(capability_resolved_at,clock_timestamp())
  WHERE attempt_id=p_attempt_id;
 -- A started/uncertain write is not called stopped. Only its future DB
 -- adoption is closed; the immutable physical attempt remains protected.
 RETURN true;
END $f$;
CREATE FUNCTION public.cancel_managed_registered_upload(p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer();
BEGIN
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id
  WHERE w.attempt_id=p_attempt_id AND w.managed AND s.customer_id=v_customer AND s.order_type='registered') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned managed attempt required'; END IF;
 RETURN swiftpress_abandoned_drafts.cancel_upload(p_attempt_id);
END $f$;
CREATE FUNCTION public.cancel_managed_guest_upload(p_session_id uuid,p_access_token text,p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 PERFORM public.validate_guest_access_token(p_session_id,p_access_token);
 IF NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w JOIN public.order_submissions s ON s.id=w.submission_id
  WHERE w.attempt_id=p_attempt_id AND w.managed AND s.guest_session_id=p_session_id AND s.order_type='walk_in') THEN
  RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned managed Guest attempt required'; END IF;
 RETURN swiftpress_abandoned_drafts.cancel_upload(p_attempt_id);
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.close_unused_managed_capability(p_attempt_id uuid) RETURNS boolean
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE w record; s record;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT submission_id INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed;
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT id,guest_session_id INTO s FROM public.order_submissions WHERE id=w.submission_id FOR UPDATE SKIP LOCKED;
 IF NOT FOUND THEN RETURN false; END IF;
 SELECT * INTO w FROM swiftpress_abandoned_drafts.writes WHERE attempt_id=p_attempt_id AND managed FOR UPDATE SKIP LOCKED;
 IF NOT FOUND OR w.writer_phase NOT IN ('prepared','receiving') THEN RETURN false; END IF;
 IF NOT (w.registration_blocked_at IS NOT NULL
  OR EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.sessions WHERE submission_id=s.id AND abandoned_at IS NOT NULL)
  OR EXISTS(SELECT 1 FROM public.guest_sessions WHERE id=s.guest_session_id AND status='terminated' AND sanitized_at IS NOT NULL)
  OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.slots WHERE submission_id=w.submission_id
   AND file_sequence=w.logical_file_sequence AND generation=w.slot_generation)) THEN RETURN false; END IF;
 -- Serialized against the single Storage-dispatch gate. A receiving HTTP body
 -- may still arrive, but it can never obtain a start acknowledgement afterward.
 -- A storage_started/uncertain attempt is NEVER closed through this path.
 UPDATE swiftpress_abandoned_drafts.writes SET writer_phase='no_write',
  registration_blocked_at=coalesce(registration_blocked_at,clock_timestamp()),
  writer_generation=coalesce(writer_generation,gen_random_uuid()),writer_closed_at=clock_timestamp(),
  admission_closed_at=coalesce(admission_closed_at,clock_timestamp()),capability_resolved_at=coalesce(capability_resolved_at,clock_timestamp())
  WHERE attempt_id=p_attempt_id;
 PERFORM swiftpress_abandoned_drafts.settle_managed_write(p_attempt_id);
 RETURN true;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.recover_upload(p_submission_id uuid,p_context jsonb) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_attempt uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(p_submission_id);
 IF p_context->>'submission_id' IS DISTINCT FROM p_submission_id::text OR p_context->>'can_upload_more' IS DISTINCT FROM 'true' THEN RETURN NULL; END IF;
 SELECT w.attempt_id INTO v_attempt FROM swiftpress_abandoned_drafts.writes w
  JOIN swiftpress_abandoned_drafts.slots sl ON sl.submission_id=w.submission_id AND sl.file_sequence=w.logical_file_sequence AND sl.generation=w.slot_generation
  WHERE w.submission_id=p_submission_id AND w.managed AND w.registration_blocked_at IS NULL
  AND writer IN ('registered_direct','guest_signed') AND writer_phase='storage_accepted' AND logical_file_id IS NULL
  AND w.logical_file_sequence=(p_context->>'next_file_sequence')::integer ORDER BY w.admitted_at,w.attempt_id LIMIT 1;
 IF v_attempt IS NULL THEN RETURN NULL; END IF;
 -- Recovery uses a durable exclusive receipt; it NEVER lists Storage or
 -- infers completion from an object which happens to be present.
 RETURN swiftpress_abandoned_drafts.register_upload(v_attempt);
END $f$;
CREATE FUNCTION public.recover_managed_registered_draft_upload(p_submission_id uuid) RETURNS uuid
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_customer uuid:=swiftpress_abandoned_drafts.require_customer();
BEGIN
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND customer_id=v_customer AND order_type='registered' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned draft required'; END IF;
 RETURN swiftpress_abandoned_drafts.recover_upload(p_submission_id,public.get_registered_customer_upload_context(p_submission_id));
END $f$;
CREATE FUNCTION public.recover_managed_guest_draft_upload(p_session_id uuid,p_access_token text,p_submission_id uuid) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE v_context jsonb; v_file uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 PERFORM 1 FROM public.order_submissions WHERE id=p_submission_id AND guest_session_id=p_session_id AND order_type='walk_in' FOR UPDATE;
 IF NOT FOUND THEN RAISE EXCEPTION USING ERRCODE='42501',MESSAGE='Owned Guest draft required'; END IF;
 v_context:=public.get_guest_upload_context(p_session_id,p_access_token,p_submission_id);
 v_file:=swiftpress_abandoned_drafts.recover_upload(p_submission_id,v_context);
 RETURN jsonb_build_object('file_id',v_file,'submission_id',p_submission_id);
END $f$;

CREATE FUNCTION public.issue_managed_draft_preview(p_file_id uuid,p_size_bytes bigint) RETURNS jsonb
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
DECLARE f record; v_attempt uuid:=gen_random_uuid(); v_secret text:=replace(gen_random_uuid()::text||gen_random_uuid()::text,'-',''); v_path text; v_slot uuid;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT id,submission_id,file_sequence,original_object_path INTO f FROM public.order_files
  WHERE id=p_file_id AND order_id IS NULL AND deleted_at IS NULL;
 IF NOT FOUND OR NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes WHERE managed AND logical_file_id=p_file_id AND object_path=f.original_object_path) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed preview file unavailable'; END IF;
 PERFORM swiftpress_abandoned_drafts.assert_upload_open(f.submission_id);
 SELECT generation INTO v_slot FROM swiftpress_abandoned_drafts.slots WHERE submission_id=f.submission_id AND file_sequence=f.file_sequence;
 IF p_size_bytes IS NULL OR p_size_bytes<=0 THEN RAISE EXCEPTION USING ERRCODE='22023',MESSAGE='Invalid preview size'; END IF;
 v_path:='validation-previews/registered/'||f.submission_id::text||'/'||f.id::text||'/'||v_attempt::text||'.pdf';
 INSERT INTO swiftpress_abandoned_drafts.writes(attempt_id,submission_id,logical_file_id,logical_file_sequence,bucket,object_path,writer,
  managed,slot_generation,ticket_digest,writer_phase,original_file_name,declared_mime_type,declared_size_bytes)
 VALUES(v_attempt,f.submission_id,f.id,f.file_sequence,'order-files',v_path,'validator',true,v_slot,
  sha256(convert_to(v_secret,'UTF8')),'prepared',f.id::text||'.pdf','application/pdf',p_size_bytes);
 RETURN jsonb_build_object('protocol',1,'attempt_id',v_attempt,'ticket',v_secret,'path',v_path);
END $f$;
CREATE FUNCTION public.find_managed_draft_preview(p_file_id uuid) RETURNS text
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
DECLARE v_path text;
BEGIN
 PERFORM swiftpress_abandoned_drafts.require_service();
 SELECT w.object_path INTO v_path FROM swiftpress_abandoned_drafts.writes w JOIN public.order_files f ON f.id=w.logical_file_id
  WHERE f.id=p_file_id AND f.deleted_at IS NULL AND f.order_id IS NULL AND w.managed AND w.writer='validator'
   AND w.writer_phase='storage_accepted' ORDER BY w.admitted_at,w.attempt_id LIMIT 1;
 RETURN v_path;
END $f$;

CREATE FUNCTION public.cp03a_file_path_matches(p_actual text,p_legacy text) RETURNS boolean
 LANGUAGE sql IMMUTABLE SECURITY DEFINER SET search_path=pg_catalog AS $f$
 SELECT coalesce(p_actual=p_legacy OR CASE WHEN p_legacy LIKE 'validation-previews/%.pdf' THEN
  left(p_actual,length(p_legacy)-3)=left(p_legacy,length(p_legacy)-4)||'/'
   AND substring(p_actual FROM length(p_legacy)-2)~'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.pdf$'
 ELSE left(p_actual,length(p_legacy)+1)=p_legacy||'/'
   AND substring(p_actual FROM length(p_legacy)+2)~'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$' END,false)
 $f$;

-- A namespace match is not ownership proof. Exact provenance is enforced on
-- every INSERT/identity UPDATE, before any downstream protected read uses it.
CREATE FUNCTION public.cp03a_guard_managed_file_identity() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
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
 RETURN NEW;
END $f$;

CREATE FUNCTION swiftpress_abandoned_drafts.immutable_managed_identity() RETURNS trigger
 LANGUAGE plpgsql SECURITY DEFINER SET search_path=pg_catalog SET lock_timeout='2s' AS $f$
BEGIN
 IF OLD.managed THEN
  IF TG_OP='DELETE' THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed write tombstone is permanent'; END IF;
  IF (NEW.attempt_id,NEW.submission_id,NEW.logical_file_sequence,NEW.slot_generation,NEW.bucket,NEW.object_path,NEW.writer,NEW.managed,NEW.ticket_digest,
    NEW.original_file_name,NEW.declared_mime_type,NEW.declared_size_bytes)
   IS DISTINCT FROM (OLD.attempt_id,OLD.submission_id,OLD.logical_file_sequence,OLD.slot_generation,OLD.bucket,OLD.object_path,OLD.writer,OLD.managed,OLD.ticket_digest,
    OLD.original_file_name,OLD.declared_mime_type,OLD.declared_size_bytes)
   OR (OLD.logical_file_id IS NOT NULL AND NEW.logical_file_id IS DISTINCT FROM OLD.logical_file_id)
   OR (OLD.writer_generation IS NOT NULL AND NEW.writer_generation IS DISTINCT FROM OLD.writer_generation) THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed write identity is immutable'; END IF;
  IF OLD.registration_blocked_at IS NOT NULL AND NEW.registration_blocked_at IS DISTINCT FROM OLD.registration_blocked_at THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Retired adoption cannot be reopened'; END IF;
  IF OLD.storage_object_id IS NOT NULL AND (NEW.storage_object_id,NEW.storage_version,NEW.storage_accepted_at)
   IS DISTINCT FROM (OLD.storage_object_id,OLD.storage_version,OLD.storage_accepted_at) THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Managed Storage receipt is immutable'; END IF;
  IF OLD.storage_model_digest IS NOT NULL AND NEW.storage_model_digest IS DISTINCT FROM OLD.storage_model_digest THEN
   RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Dispatch model cannot be replaced'; END IF;
 END IF;
 IF TG_OP='DELETE' THEN RETURN OLD; END IF; RETURN NEW;
END $f$;
CREATE TRIGGER cp03a_immutable_managed_write BEFORE UPDATE OR DELETE ON swiftpress_abandoned_drafts.writes
 FOR EACH ROW EXECUTE FUNCTION swiftpress_abandoned_drafts.immutable_managed_identity();

REVOKE ALL ON ALL FUNCTIONS IN SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON ALL TABLES IN SCHEMA swiftpress_abandoned_drafts FROM PUBLIC,anon,authenticated,service_role;
REVOKE ALL ON FUNCTION public.issue_registered_draft_upload(uuid,text,text,bigint),
 public.issue_guest_draft_upload(uuid,text,uuid,text,text,bigint),public.claim_managed_draft_write(uuid,text),
 public.start_managed_draft_storage_write(uuid,uuid),public.observe_managed_draft_write(uuid,uuid,text,uuid),
 public.renew_managed_draft_writer_presence(uuid,uuid),
 public.register_managed_registered_draft_file(uuid),public.register_managed_guest_draft_file(uuid,text,uuid),
 public.issue_managed_draft_preview(uuid,bigint),public.find_managed_draft_preview(uuid),public.cp03a_file_path_matches(text,text),
 public.recover_managed_registered_draft_upload(uuid),public.recover_managed_guest_draft_upload(uuid,text,uuid),
 public.cancel_managed_registered_upload(uuid),public.cancel_managed_guest_upload(uuid,text,uuid),
 public.cp03a_guard_managed_file_identity()
 FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.issue_registered_draft_upload(uuid,text,text,bigint),public.register_managed_registered_draft_file(uuid),
 public.recover_managed_registered_draft_upload(uuid),public.cancel_managed_registered_upload(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.issue_guest_draft_upload(uuid,text,uuid,text,text,bigint),public.claim_managed_draft_write(uuid,text),
 public.start_managed_draft_storage_write(uuid,uuid),public.observe_managed_draft_write(uuid,uuid,text,uuid),public.renew_managed_draft_writer_presence(uuid,uuid),
 public.register_managed_guest_draft_file(uuid,text,uuid),public.issue_managed_draft_preview(uuid,bigint),public.find_managed_draft_preview(uuid),
 public.recover_managed_guest_draft_upload(uuid,text,uuid),public.cancel_managed_guest_upload(uuid,text,uuid) TO service_role;
GRANT EXECUTE ON FUNCTION public.cp03a_file_path_matches(text,text) TO swiftpress_file_removal_owner,
 swiftpress_registered_order_owner,swiftpress_secure_file_authorization_owner;
GRANT EXECUTE ON FUNCTION public.has_unresolved_draft_writes(uuid,uuid) TO swiftpress_file_removal_owner;
GRANT EXECUTE ON FUNCTION public.cp03a_guard_managed_file_identity() TO postgres;
DO $disabled$ BEGIN
 IF EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.coordinator WHERE writer_boundary_enabled OR identity_mapping_ready
  OR writer_model_accepted OR deletion_enabled OR eligibility_enabled) THEN RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exclusive writer must install disabled'; END IF;
END $disabled$;
RESET ROLE;
CREATE TRIGGER cp03a_managed_file_identity BEFORE INSERT OR UPDATE ON public.order_files
 FOR EACH ROW EXECUTE FUNCTION public.cp03a_guard_managed_file_identity();
SET LOCAL ROLE swiftpress_function_owner;
REVOKE EXECUTE ON FUNCTION public.cp03a_guard_managed_file_identity() FROM postgres;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
DO $post$ BEGIN
 IF EXISTS((SELECT roleid,member,grantor,admin_option,inherit_option,set_option FROM pg_catalog.pg_auth_members
  WHERE roleid='swiftpress_function_owner'::regrole EXCEPT SELECT * FROM cp03a_writer_memberships)
 UNION ALL (SELECT * FROM cp03a_writer_memberships EXCEPT SELECT roleid,member,grantor,admin_option,inherit_option,set_option
  FROM pg_catalog.pg_auth_members WHERE roleid='swiftpress_function_owner'::regrole))
 OR pg_catalog.has_schema_privilege('swiftpress_function_owner','public','CREATE')
 OR EXISTS(SELECT 1 FROM pg_catalog.pg_roles r WHERE r.rolname IN ('anon','authenticated','service_role')
  AND pg_catalog.has_schema_privilege(r.oid,'swiftpress_abandoned_drafts','USAGE')) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exclusive writer security postcondition failed'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_proc p JOIN pg_catalog.pg_namespace n ON n.oid=p.pronamespace
  WHERE (n.nspname='swiftpress_abandoned_drafts' OR (n.nspname='public' AND p.proname IN
   ('issue_registered_draft_upload','issue_guest_draft_upload','claim_managed_draft_write',
    'start_managed_draft_storage_write','renew_managed_draft_writer_presence','observe_managed_draft_write',
    'register_managed_registered_draft_file','register_managed_guest_draft_file','issue_managed_draft_preview',
    'find_managed_draft_preview','recover_managed_registered_draft_upload','recover_managed_guest_draft_upload',
    'cancel_managed_registered_upload','cancel_managed_guest_upload','cp03a_file_path_matches','cp03a_guard_managed_file_identity',
    'has_unresolved_draft_writes')))
   AND (p.proowner<>'swiftpress_function_owner'::regrole OR NOT p.prosecdef
    OR NOT('search_path=pg_catalog'=ANY(coalesce(p.proconfig,ARRAY[]::text[])))
    OR pg_catalog.has_function_privilege('anon',p.oid,'EXECUTE'))) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exclusive writer function security failed'; END IF;
 IF EXISTS(SELECT 1 FROM pg_catalog.pg_class c JOIN pg_catalog.pg_namespace n ON n.oid=c.relnamespace
  WHERE n.nspname='swiftpress_abandoned_drafts' AND c.relkind='r'
   AND (c.relowner<>'swiftpress_function_owner'::regrole OR NOT c.relrowsecurity OR NOT c.relforcerowsecurity)) THEN
  RAISE EXCEPTION USING ERRCODE='55000',MESSAGE='Exclusive writer table security failed'; END IF;
END $post$;
COMMIT;
