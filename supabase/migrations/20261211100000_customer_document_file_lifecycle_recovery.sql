-- Customer document removal/replacement recovery.
-- Application first, database second. No physical deletion, no table or provider change.
BEGIN;
SET LOCAL search_path=pg_catalog;
SET LOCAL lock_timeout='3s';
SET LOCAL statement_timeout='30s';
CREATE TEMP TABLE upload317_functions ON COMMIT DROP AS SELECT oid,prosrc,to_jsonb(p)-'prosrc' AS metadata FROM pg_proc p;
CREATE TEMP TABLE upload317_members ON COMMIT DROP AS SELECT * FROM pg_auth_members;
CREATE TEMP TABLE upload317_schemas ON COMMIT DROP AS SELECT oid,nspacl FROM pg_namespace;
DO $guard$ BEGIN
 IF current_user<>'postgres' OR md5(replace(pg_get_functiondef('public.get_registered_customer_upload_context(uuid)'::regprocedure),chr(13),''))<>'5a179e4039f05f0e562c76a332fb56e3' OR
  md5(replace(pg_get_functiondef('public.get_guest_upload_context(uuid,text,uuid)'::regprocedure),chr(13),''))<>'7659441f29795d165c2fbbdb0048de58' OR
  md5(replace(pg_get_functiondef('public.guard_customer_removal_pending_active_file()'::regprocedure),chr(13),''))<>'0bb2b9484db5bd7ceef745b4d97fd315' OR
  md5(replace(pg_get_functiondef('public.guard_customer_removal_pending_continuation()'::regprocedure),chr(13),''))<>'3a8983786f570bc43cc64ca0434d744a' OR
  md5(replace(pg_get_functiondef('swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure),chr(13),''))<>'f702982a692705864e201e6eaa1bee36' OR
  md5(replace(pg_get_functiondef('public.validate_service_file_limit()'::regprocedure),chr(13),''))<>'748a1a96d0c079ef5e70d2b2bc1cde75' OR
  md5(replace(pg_get_functiondef('public.prepare_customer_analyzed_file_removal_core(text,uuid,uuid,text,uuid,uuid)'::regprocedure),chr(13),''))<>'93cff812df43194aceb5710af9e6af41' THEN RAISE EXCEPTION 'Document lifecycle predecessor drift' USING ERRCODE='55000'; END IF;
END $guard$;
GRANT swiftpress_function_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_function_owner;
SET LOCAL ROLE swiftpress_function_owner;
CREATE FUNCTION public.customer_draft_removal_blocks(p_submission_id uuid,p_file_id uuid)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path=pg_catalog AS $blocks$
 SELECT EXISTS(SELECT 1 FROM public.order_files f JOIN public.order_submissions s ON s.id=f.submission_id
 WHERE f.id=p_file_id AND f.submission_id=p_submission_id AND f.deleted_at IS NOT NULL
  AND f.deletion_reason='customer_removed_before_proceed' AND (
   s.service_code NOT IN ('bw_print','colored_print','book_binding') OR
   NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
    WHERE w.submission_id=f.submission_id AND w.logical_file_id=f.id AND w.managed
     AND w.bucket=f.original_bucket AND w.object_path=f.original_object_path
     AND w.logical_file_sequence=f.file_sequence AND w.state IN ('resolved','retired')
     AND w.writer_phase='storage_accepted' AND w.writer_closed_at IS NOT NULL
     AND swiftpress_abandoned_drafts.managed_model_current(w.attempt_id)
     AND w.registration_observed_at IS NOT NULL AND w.admission_closed_at IS NOT NULL
     AND w.capability_resolved_at IS NOT NULL) OR
   EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w
    WHERE w.submission_id=f.submission_id AND (w.logical_file_id=f.id OR w.logical_file_sequence=f.file_sequence)
     AND (w.state NOT IN ('resolved','retired') OR w.writer_closed_at IS NULL))));
$blocks$;
REVOKE ALL ON FUNCTION public.customer_draft_removal_blocks(uuid,uuid) FROM PUBLIC,anon,authenticated,service_role;
GRANT EXECUTE ON FUNCTION public.customer_draft_removal_blocks(uuid,uuid) TO swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.get_registered_customer_upload_context(p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE
  v_customer_id uuid;

  v_branch_id uuid;
  v_service_code text;
  v_submission_status public.submission_status;
  v_branch_locked_at timestamp with time zone;
  v_configuration_locked_at timestamp with time zone;

  v_branch_is_active boolean;

  v_maximum_files smallint;
  v_maximum_file_size_bytes bigint;
  v_allowed_extensions text[];
  v_allowed_mime_types text[];

  v_file_count integer;
  v_files jsonb;
  v_pending_removals jsonb;

  v_max_file_sequence integer;
  v_next_file_sequence integer;
  v_next_storage_object_name text;
BEGIN
  v_customer_id :=
    public.current_profile_id();

  IF v_customer_id IS NULL
     OR public.current_user_role() IS DISTINCT FROM
       'customer'::public.user_role THEN
    RAISE EXCEPTION
      'SwiftPress upload-context read requires an active Registered Customer profile'
      USING ERRCODE = '42501';
  END IF;

  IF p_submission_id IS NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission identifier must not be NULL'
      USING ERRCODE = '22004';
  END IF;

  -- The existing protected-owner order_submissions SELECT policy
  -- makes another customer's Registered submission invisible.
  --
  -- Missing and other-customer submissions therefore share the
  -- same externally observable result.
  SELECT
    submission_record.branch_id,
    submission_record.service_code,
    submission_record.status,
    submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO
    v_branch_id,
    v_service_code,
    v_submission_status,
    v_branch_locked_at,
    v_configuration_locked_at
  FROM public.order_submissions AS submission_record
  WHERE submission_record.id =
    p_submission_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress Registered-Customer submission does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF v_submission_status IS DISTINCT FROM
     'draft'::public.submission_status THEN
    RAISE EXCEPTION
      'SwiftPress submission no longer accepts upload-context reads'
      USING ERRCODE = '55000';
  END IF;

  IF v_configuration_locked_at IS NOT NULL THEN
    RAISE EXCEPTION
      'SwiftPress submission configuration is already locked'
      USING ERRCODE = '55000';
  END IF;

  -- This is a read-only context operation.
  --
  -- Do not add FOR UPDATE or FOR SHARE. Storage admission and
  -- active-file registration remain the authoritative write-time
  -- revalidation boundaries.
  SELECT branch_record.is_active
  INTO v_branch_is_active
  FROM public.branches AS branch_record
  WHERE branch_record.id =
    v_branch_id;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission branch does not exist'
      USING ERRCODE = 'P0002';
  END IF;

  IF NOT v_branch_is_active THEN
    RAISE EXCEPTION
      'SwiftPress submission branch is inactive'
      USING ERRCODE = '55000';
  END IF;

  SELECT
    service_record.maximum_files,
    service_record.maximum_file_size_bytes,
    service_record.allowed_extensions,
    service_record.allowed_mime_types
  INTO
    v_maximum_files,
    v_maximum_file_size_bytes,
    v_allowed_extensions,
    v_allowed_mime_types
  FROM public.public_service_catalog AS service_record
  WHERE service_record.code =
      v_service_code
    AND service_record.allows_registered_orders = true;

  IF NOT FOUND THEN
    RAISE EXCEPTION
      'SwiftPress submission service is inactive or does not allow Registered-Customer ordering'
      USING ERRCODE = '55000';
  END IF;

  -- Return only active file metadata to the customer-facing
  -- context.
  --
  -- Deleted rows remain internally visible to the protected
  -- owner so that an occupied UNIQUE(submission_id,file_sequence)
  -- slot is never accidentally proposed again.
  -- One identical RLS-filtered relation supplies active, retired and sequence metadata.
  SELECT count(*) FILTER (WHERE f.deleted_at IS NULL)::integer,
    coalesce(jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,
      'original_file_name',f.original_file_name,'mime_type',f.mime_type,
      'extension',f.extension,'size_bytes',f.size_bytes,'validation_status',f.validation_status,
      'validation_message',f.validation_message) ORDER BY f.file_sequence)
      FILTER (WHERE f.deleted_at IS NULL),'[]'::jsonb),
    coalesce(jsonb_agg(jsonb_build_object('id',f.id,'file_sequence',f.file_sequence,
      'original_file_name',f.original_file_name) ORDER BY f.file_sequence)
      FILTER (WHERE f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed' AND public.customer_draft_removal_blocks(f.submission_id,f.id)),'[]'::jsonb),
    coalesce(max(f.file_sequence),0)
  INTO v_file_count,v_files,v_pending_removals,v_max_file_sequence
  FROM public.order_files f WHERE f.submission_id=p_submission_id;
  IF v_service_code<>'photo_print' AND pg_catalog.jsonb_array_length(v_pending_removals)>0 THEN
    v_next_file_sequence:=NULL;
    v_next_storage_object_name:=NULL;
  ELSE
  -- Select the lowest currently unoccupied physical file slot.
  --
  -- This intentionally does not use MAX(file_sequence) + 1.
  -- A caller may already have an occupied later slot, and the
  -- UNIQUE(submission_id,file_sequence) contract means only an
  -- actually unused slot is safe to propose.
  IF v_service_code='photo_print' THEN
    IF v_file_count=0 THEN SELECT greatest(v_max_file_sequence,coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=p_submission_id),0))+1 INTO v_next_file_sequence; END IF;
  ELSIF v_service_code IN ('bw_print','colored_print','book_binding') THEN
    IF v_file_count<v_maximum_files THEN
      SELECT greatest(v_max_file_sequence,coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=p_submission_id),0))+1 INTO v_next_file_sequence;
    END IF;
  ELSE
  SELECT slot_record.file_sequence
  INTO v_next_file_sequence
  FROM pg_catalog.generate_series(
    1,
    v_maximum_files::integer
  ) AS slot_record(file_sequence)
  WHERE NOT EXISTS (
    SELECT 1
    FROM public.order_files AS occupied_file
    WHERE occupied_file.submission_id =
        p_submission_id
      AND occupied_file.file_sequence =
        slot_record.file_sequence
  )
  ORDER BY slot_record.file_sequence
  LIMIT 1;

  END IF;
  IF v_next_file_sequence IS NOT NULL THEN
    v_next_storage_object_name :=
      pg_catalog.format(
        'registered/%s/%s/%s',
        v_customer_id,
        p_submission_id,
        v_next_file_sequence
      );
  ELSE
    v_next_storage_object_name := NULL;
  END IF;
  END IF;

  RETURN (CASE WHEN v_service_code='photo_print' THEN '{"photo_lifecycle_version":1}'::jsonb WHEN v_service_code IN ('bw_print','colored_print','book_binding') THEN '{"document_lifecycle_version":1}'::jsonb ELSE '{}'::jsonb END)||jsonb_build_object(
    'submission_id',
    p_submission_id,
    'branch_id',
    v_branch_id,
    'service_code',
    v_service_code,
    'branch_locked',
    v_branch_locked_at IS NOT NULL,
    'maximum_files',
    v_maximum_files,
    'maximum_file_size_bytes',
    v_maximum_file_size_bytes,
    'allowed_extensions',
    v_allowed_extensions,
    'allowed_mime_types',
    v_allowed_mime_types,
    'file_count',
    v_file_count,
    'can_upload_more',
    v_next_file_sequence IS NOT NULL,
    'next_file_sequence',
    v_next_file_sequence,
    'next_storage_object_name',
    v_next_storage_object_name,
    'pending_removals',
    v_pending_removals,
    'files',
    v_files
  );
END;
$function$
;
CREATE OR REPLACE FUNCTION public.get_guest_upload_context(p_session_id uuid, p_access_token text, p_submission_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE s record; c jsonb; result jsonb; next_seq integer; pending_count integer;
BEGIN
 IF NOT swiftpress_file_retention.submission_open(p_submission_id) THEN RAISE EXCEPTION 'This order setup has expired' USING ERRCODE='55000'; END IF;

  c:=public.validate_guest_access_token($1,$2);
  SELECT submission_record.id,submission_record.branch_id,submission_record.guest_session_id,
    submission_record.service_code,submission_record.order_type,submission_record.status,
    submission_record.expires_at,submission_record.branch_locked_at,
    submission_record.configuration_locked_at
  INTO s FROM public.order_submissions submission_record
  WHERE submission_record.id=$3 AND submission_record.guest_session_id=$1
    AND submission_record.branch_id=(c->>'branch_id')::uuid
    AND submission_record.order_type='walk_in';
  IF NOT FOUND THEN RAISE EXCEPTION 'SwiftPress Guest submission is unavailable' USING ERRCODE='P0002'; END IF;
  SELECT pg_catalog.count(*) INTO pending_count FROM public.order_files f
    WHERE f.submission_id=s.id AND f.deleted_at IS NOT NULL
      AND f.deletion_reason='customer_removed_before_proceed' AND public.customer_draft_removal_blocks(f.submission_id,f.id);
  IF pending_count=0 OR s.service_code='photo_print' THEN
  IF s.service_code='photo_print' THEN
    IF NOT EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL) THEN SELECT greatest(coalesce((SELECT max(f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id),0),coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=s.id),0))+1 INTO next_seq; END IF;
  ELSIF s.service_code IN ('bw_print','colored_print','book_binding') THEN
    IF (SELECT count(*) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL)<(SELECT maximum_files FROM public.public_service_catalog WHERE code=s.service_code) THEN
      SELECT greatest(coalesce((SELECT max(f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id),0),coalesce((SELECT max(w.logical_file_sequence) FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=s.id),0))+1 INTO next_seq;
    END IF;
  ELSE
  SELECT slot.file_sequence INTO next_seq
    FROM pg_catalog.generate_series(1,(SELECT v.maximum_files FROM public.public_service_catalog v
      WHERE v.code=s.service_code AND v.allows_walk_in_orders)) slot(file_sequence)
    WHERE NOT EXISTS (SELECT 1 FROM public.order_files f
      WHERE f.submission_id=s.id AND f.file_sequence=slot.file_sequence)
    ORDER BY slot.file_sequence LIMIT 1;
  END IF;
  END IF;
  SELECT (CASE WHEN s.service_code='photo_print' THEN '{"photo_lifecycle_version":1}'::jsonb WHEN s.service_code IN ('bw_print','colored_print','book_binding') THEN '{"document_lifecycle_version":1}'::jsonb ELSE '{}'::jsonb END)||pg_catalog.jsonb_build_object('submission_id',s.id,'branch_id',s.branch_id,
    'service_code',s.service_code,'status',s.status,'expires_at',s.expires_at,
    'branch_locked_at',s.branch_locked_at,'configuration_locked_at',s.configuration_locked_at,
    'maximum_files',v.maximum_files,'maximum_file_size_bytes',v.maximum_file_size_bytes,
    'allowed_extensions',v.allowed_extensions,'allowed_mime_types',v.allowed_mime_types,
    'next_file_sequence',CASE WHEN next_seq IS NOT NULL THEN next_seq ELSE NULL END,
    'next_storage_object_name',CASE WHEN next_seq IS NOT NULL THEN pg_catalog.format('walk-in/%s/%s/%s',$1,s.id,next_seq) ELSE NULL END,
    'can_upload_more',s.status='draft' AND s.configuration_locked_at IS NULL
      AND s.expires_at>pg_catalog.clock_timestamp() AND next_seq IS NOT NULL,
    'pending_removals',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name)
      ORDER BY f.file_sequence) FROM public.order_files f WHERE f.submission_id=s.id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed' AND public.customer_draft_removal_blocks(f.submission_id,f.id)),'[]'::jsonb),
    'files',COALESCE((SELECT pg_catalog.jsonb_agg(pg_catalog.jsonb_build_object(
      'id',f.id,'file_sequence',f.file_sequence,'original_file_name',f.original_file_name,
      'mime_type',f.mime_type,'extension',f.extension,'size_bytes',f.size_bytes,
      'validation_status',f.validation_status,'validation_message',f.validation_message)
      ORDER BY f.file_sequence) FROM public.order_files f
      WHERE f.submission_id=s.id AND f.deleted_at IS NULL),'[]'::jsonb))
  INTO result FROM public.public_service_catalog v
  WHERE v.code=s.service_code AND v.allows_walk_in_orders;
  IF result IS NULL THEN RAISE EXCEPTION 'SwiftPress Guest service is unavailable' USING ERRCODE='55000'; END IF;
  RETURN result;
END;$function$
;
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
 IF NOT FOUND OR o.version IS NULL OR o.version::text IS DISTINCT FROM v.storage_version OR o.metadata IS NULL OR (s.service_code NOT IN ('photo_print','bw_print','colored_print','book_binding') AND v.logical_file_sequence>c.maximum_files)
  OR (s.service_code IN ('photo_print','bw_print','colored_print','book_binding') AND (SELECT count(*) FROM public.order_files f WHERE f.submission_id=v.submission_id AND f.deleted_at IS NULL)>=c.maximum_files) OR v.declared_size_bytes>c.maximum_file_size_bytes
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
END $function$
;
CREATE OR REPLACE FUNCTION public.validate_service_file_limit()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_maximum_files smallint; v_maximum_file_size_bytes bigint;
BEGIN
  IF TG_OP='INSERT' AND NEW.deleted_at IS NOT NULL AND
     NEW.deletion_reason='customer_removed_before_proceed' THEN
    RETURN NEW;
  END IF;
  SELECT service_record.maximum_files,service_record.maximum_file_size_bytes
  INTO v_maximum_files,v_maximum_file_size_bytes
  FROM public.order_submissions AS submission_record
  JOIN public.public_service_catalog AS service_record
    ON service_record.code=submission_record.service_code
  WHERE submission_record.id=NEW.submission_id;
  IF NOT FOUND THEN
    RAISE EXCEPTION 'SwiftPress service file-limit context is unavailable'
      USING ERRCODE='23514';
  END IF;
  IF (NEW.file_sequence>v_maximum_files AND NOT EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id AND s.service_code IN ('photo_print','bw_print','colored_print','book_binding')))
    OR EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id AND s.service_code IN ('photo_print','bw_print','colored_print','book_binding') AND NEW.deleted_at IS NULL AND (SELECT count(*) FROM public.order_files f WHERE f.submission_id=s.id AND f.deleted_at IS NULL AND f.id<>NEW.id)>=v_maximum_files) THEN
    RAISE EXCEPTION USING MESSAGE=pg_catalog.format(
      'SwiftPress file sequence %s exceeds service maximum %s',
      NEW.file_sequence,v_maximum_files),ERRCODE='23514';
  END IF;
  IF NEW.size_bytes>v_maximum_file_size_bytes THEN
    RAISE EXCEPTION USING MESSAGE=pg_catalog.format(
      'SwiftPress file size %s exceeds service maximum %s bytes',
      NEW.size_bytes,v_maximum_file_size_bytes),ERRCODE='23514';
  END IF;
  RETURN NEW;
END $function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_function_owner;
REVOKE swiftpress_function_owner FROM postgres GRANTED BY postgres;
GRANT swiftpress_file_removal_owner TO postgres WITH ADMIN FALSE,INHERIT FALSE,SET TRUE GRANTED BY postgres;
GRANT CREATE ON SCHEMA public TO swiftpress_file_removal_owner;
SET LOCAL ROLE swiftpress_file_removal_owner;
CREATE OR REPLACE FUNCTION public.guard_customer_removal_pending_active_file()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
BEGIN
  IF NEW.deleted_at IS NOT NULL THEN RETURN NEW; END IF;
  PERFORM 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id FOR UPDATE;
  IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=NEW.submission_id AND s.service_code='photo_print') THEN
    IF EXISTS(SELECT 1 FROM public.order_files f WHERE f.submission_id=NEW.submission_id AND f.deleted_at IS NULL)
      OR NEW.file_sequence<=coalesce((SELECT max(f.file_sequence) FROM public.order_files f WHERE f.submission_id=NEW.submission_id),0)
      OR NEW.order_id IS NOT NULL OR (cardinality(string_to_array(NEW.original_object_path,'/'))=4 AND NOT EXISTS(SELECT 1 FROM swiftpress_abandoned_drafts.writes w WHERE w.submission_id=NEW.submission_id AND w.object_path=NEW.original_object_path AND w.logical_file_sequence=NEW.file_sequence AND w.logical_file_id IS NULL AND w.registration_blocked_at IS NULL AND NOT w.managed AND w.writer IN ('registered_direct','guest_signed'))) THEN RAISE EXCEPTION 'Photo generation is stale or already active' USING ERRCODE='PT409'; END IF;
    RETURN NEW;
  END IF;
  IF EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=NEW.submission_id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed' AND public.customer_draft_removal_blocks(f.submission_id,f.id)) THEN
    RAISE EXCEPTION 'SwiftPress file removal must finish before uploading'
      USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END $function$
;
CREATE OR REPLACE FUNCTION public.guard_customer_removal_pending_continuation()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE v_submission_id uuid;
BEGIN
  IF TG_TABLE_NAME='order_submissions' THEN
    v_submission_id:=NEW.id;
  ELSE
    v_submission_id:=NEW.submission_id;
    PERFORM 1 FROM public.order_submissions s WHERE s.id=v_submission_id FOR UPDATE;
  END IF;
  IF EXISTS(SELECT 1 FROM public.order_submissions s WHERE s.id=v_submission_id AND s.service_code='photo_print') THEN
    IF TG_TABLE_NAME='order_submissions' THEN
      IF NEW.photo_option_id IS NULL AND NEW.calculation_snapshot='{}'::jsonb AND NEW.total_amount=0 AND NEW.configuration_locked_at IS NULL THEN RETURN NEW; END IF;
    END IF;
    IF (SELECT count(*) FROM public.order_files f WHERE f.submission_id=v_submission_id AND f.deleted_at IS NULL AND f.validation_status='valid')=1 THEN RETURN NEW; END IF;
  END IF;
  IF EXISTS (SELECT 1 FROM public.order_files f WHERE f.submission_id=v_submission_id
      AND f.deleted_at IS NOT NULL AND f.deletion_reason='customer_removed_before_proceed' AND public.customer_draft_removal_blocks(f.submission_id,f.id)) THEN
    RAISE EXCEPTION 'SwiftPress file removal must finish before continuing'
      USING ERRCODE='55000';
  END IF;
  RETURN NEW;
END $function$
;
CREATE OR REPLACE FUNCTION public.prepare_customer_analyzed_file_removal_core(p_actor text, p_customer_id uuid, p_session_id uuid, p_access_token text, p_submission_id uuid, p_file_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SET search_path TO 'pg_catalog'
AS $function$
DECLARE s record; f record; c jsonb; expected_path text; expected_scope text;
BEGIN
  IF NOT public.swiftpress_is_service_role_request() THEN
    RAISE EXCEPTION 'Trusted file-removal boundary required' USING ERRCODE='42501';
  END IF;
  IF p_submission_id IS NULL OR p_file_id IS NULL OR p_actor NOT IN ('registered','guest') THEN
    RAISE EXCEPTION 'Invalid removal request' USING ERRCODE='22023';
  END IF;
  IF p_actor='guest' THEN
    c:=public.validate_guest_access_token(p_session_id,p_access_token);
  ELSIF p_customer_id IS NULL THEN
    RAISE EXCEPTION 'Invalid customer' USING ERRCODE='22023';
  END IF;

  PERFORM pg_catalog.pg_advisory_xact_lock(pg_catalog.hashtextextended(
    'swiftpress:file-analysis:file:'||p_file_id::text,0));
  SELECT x.id,x.service_code INTO s FROM public.order_submissions x
    WHERE x.id=p_submission_id AND x.status='draft' AND x.configuration_locked_at IS NULL
      AND x.expires_at>clock_timestamp() AND x.branch_locked_at IS NOT NULL
      AND x.service_code IN ('bw_print','colored_print','book_binding')
      AND ((p_actor='registered' AND x.order_type='registered'
            AND x.customer_id=p_customer_id AND x.guest_session_id IS NULL)
        OR (p_actor='guest' AND x.order_type='walk_in' AND x.customer_id IS NULL
            AND x.guest_session_id=p_session_id AND x.branch_id=(c->>'branch_id')::uuid))
      AND NOT EXISTS (SELECT 1 FROM public.orders o WHERE o.submission_id=x.id)
      AND NOT EXISTS (SELECT 1 FROM public.payments p WHERE p.submission_id=x.id)
    FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','protected'); END IF;
  SELECT id,file_sequence,order_id,original_bucket,original_object_path,storage_scope,
    cleanup_claimed_at,cleanup_claim_id,deleted_at,deletion_reason
  INTO f FROM public.order_files WHERE id=p_file_id AND submission_id=s.id FOR UPDATE;
  IF NOT FOUND THEN RETURN jsonb_build_object('status','already_removed'); END IF;
  IF f.deleted_at IS NOT NULL AND f.deletion_reason IN ('customer_removed_after_analysis','customer_removed_before_proceed') THEN
    RETURN jsonb_build_object('protocol',2,'status','logical_removed',
      'logical_removed',true,'file_id',f.id,'submission_id',s.id,
      'cleanup_pending',true,'physical_deleted',false);
  END IF;
  expected_path:=format('%s/%s/%s/%s',
    CASE WHEN p_actor='guest' THEN 'walk-in' ELSE 'registered' END,
    CASE WHEN p_actor='guest' THEN p_session_id ELSE p_customer_id END,s.id,f.file_sequence);
  IF public.cp03a_file_path_matches(f.original_object_path,expected_path) THEN
    expected_path:=f.original_object_path;
  END IF;
  expected_scope:=CASE WHEN p_actor='guest' THEN 'walk_in_temporary' ELSE 'registered' END;
  IF f.deleted_at IS NOT NULL OR f.order_id IS NOT NULL OR f.cleanup_claimed_at IS NOT NULL
    OR f.cleanup_claim_id IS NOT NULL OR f.original_bucket IS DISTINCT FROM 'order-files'
    OR f.original_object_path IS DISTINCT FROM expected_path OR f.storage_scope::text<>expected_scope
    OR (cardinality(string_to_array(f.original_object_path,'/'))=5
        AND public.has_unresolved_draft_writes(s.id,f.id))
    OR EXISTS (SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id AND a.status<>'completed')
    OR EXISTS (SELECT 1 FROM public.submission_cost_items i WHERE i.submission_id=s.id AND i.service_code<>s.service_code)
  THEN RETURN jsonb_build_object('status','protected'); END IF;

  -- All quotation lines, including those for other still-active files, become
  -- non-authoritative. Their prices must be regenerated by the existing Save action.
  DELETE FROM public.submission_cost_items WHERE submission_id=s.id AND service_code=s.service_code;
  IF EXISTS(SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id) THEN
    DELETE FROM public.submission_finishing_items WHERE submission_id=s.id;
  ELSE
    -- Keep independent saved finishing choices; remove only this file's targets.
    DELETE FROM public.submission_finishing_items WHERE submission_id=s.id AND target_file_id=f.id;
  END IF;
  UPDATE public.order_submissions SET total_pages=NULL,subtotal_amount=0,finishing_amount=0,
    addon_amount=0,total_amount=0,calculation_snapshot='{}'::jsonb,
    uses_provisional_configuration=false WHERE id=s.id;
  UPDATE public.order_files SET deleted_at=clock_timestamp(),
    deletion_reason=CASE WHEN EXISTS(SELECT 1 FROM public.file_analyses a WHERE a.file_id=f.id) THEN 'customer_removed_after_analysis' ELSE 'customer_removed_before_proceed' END,retention_delete_at=NULL WHERE id=f.id;
  RETURN jsonb_build_object('protocol',2,'status','logical_removed','logical_removed',true,
    'file_id',f.id,'submission_id',s.id,'cleanup_pending',true,'physical_deleted',false);
END $function$
;
RESET ROLE;
REVOKE CREATE ON SCHEMA public FROM swiftpress_file_removal_owner;
REVOKE swiftpress_file_removal_owner FROM postgres GRANTED BY postgres;
DO $verify$ BEGIN
 IF EXISTS(SELECT 1 FROM upload317_functions o JOIN pg_proc p USING(oid) WHERE o.prosrc IS DISTINCT FROM p.prosrc AND p.oid NOT IN ('public.get_registered_customer_upload_context(uuid)'::regprocedure,'public.get_guest_upload_context(uuid,text,uuid)'::regprocedure,'public.guard_customer_removal_pending_active_file()'::regprocedure,'public.guard_customer_removal_pending_continuation()'::regprocedure,'swiftpress_abandoned_drafts.register_upload(uuid)'::regprocedure,'public.validate_service_file_limit()'::regprocedure,'public.prepare_customer_analyzed_file_removal_core(text,uuid,uuid,text,uuid,uuid)'::regprocedure)) THEN RAISE EXCEPTION 'Unrelated routine changed' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM upload317_functions o JOIN pg_proc p USING(oid) WHERE o.metadata IS DISTINCT FROM to_jsonb(p)-'prosrc') THEN RAISE EXCEPTION 'Existing function metadata changed' USING ERRCODE='55000'; END IF;
 IF EXISTS(SELECT 1 FROM upload317_schemas o JOIN pg_namespace n USING(oid) WHERE o.nspacl IS DISTINCT FROM n.nspacl) THEN RAISE EXCEPTION 'Schema grants changed' USING ERRCODE='55000'; END IF;
 IF EXISTS((SELECT * FROM pg_auth_members EXCEPT SELECT * FROM upload317_members) UNION ALL (SELECT * FROM upload317_members EXCEPT SELECT * FROM pg_auth_members)) THEN RAISE EXCEPTION 'Role memberships changed' USING ERRCODE='55000'; END IF;
END $verify$;
COMMIT;
